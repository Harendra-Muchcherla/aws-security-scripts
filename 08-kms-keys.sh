#!/bin/bash
# KMS Keys Script
# Creates and manages Customer Managed Keys (CMK)

source "$(dirname "$0")/00-config.sh"

KMS_LOG="$LOG_DIR/kms_keys_${TIMESTAMP}.log"

# Function to create KMS key
create_kms_key() {
    local profile=$1
    local key_alias=$2
    local key_description=$3

    log_info "Creating KMS key for profile: $profile"

    # Get account ID
    local account_id=$(aws sts get-caller-identity --profile "$profile" --query 'Account' --output text 2>/dev/null)

    # Check if key already exists
    local existing_key=$(aws kms list-aliases --profile "$profile" --query "Aliases[?AliasName=='alias/$key_alias'].TargetKeyId" --output text 2>/dev/null)

    if [ -n "$existing_key" ]; then
        log_info "KMS key $key_alias already exists for profile: $profile"
        echo "$profile,$key_alias,$existing_key" >> "$KMS_LOG"
        return
    fi

    # Create key
    local key_policy=$(cat <<EOF
{
    "Version": "2012-10-17",
    "Id": "key-policy",
    "Statement": [
        {
            "Sid": "Enable IAM User Permissions",
            "Effect": "Allow",
            "Principal": {"AWS": "arn:aws:iam::${account_id}:root"},
            "Action": "kms:*",
            "Resource": "*"
        },
        {
            "Sid": "Allow use of key",
            "Effect": "Allow",
            "Principal": {"AWS": "*"},
            "Action": [
                "kms:Encrypt",
                "kms:Decrypt",
                "kms:ReEncrypt*",
                "kms:GenerateDataKey*",
                "kms:DescribeKey",
                "kms:CreateGrant"
            ],
            "Resource": "*",
            "Condition": {
                "StringEquals": {
                    "kms:ViaService": "ec2.amazonaws.com",
                    "kms:CallerAccount": "${account_id}"
                }
            }
        }
    ]
}
EOF
)

    local key_id=$(aws kms create-key \
        --profile "$profile" \
        --description "$key_description" \
        --key-usage ENCRYPT_DECRYPT \
        --origin AWS_KMS \
        --key-spec SYMMETRIC_DEFAULT \
        --policy "$key_policy" \
        --query 'KeyMetadata.KeyId' \
        --output text 2>/dev/null)

    if [ -n "$key_id" ]; then
        # Create alias
        aws kms create-alias \
            --profile "$profile" \
            --alias-name "alias/$key_alias" \
            --target-key-id "$key_id" \
            2>/dev/null

        log_success "KMS key created: $key_alias ($key_id) for profile: $profile"
        echo "$profile,$key_alias,$key_id" >> "$KMS_LOG"
    else
        log_error "Failed to create KMS key for profile: $profile"
        echo "$profile,$key_alias,FAILED" >> "$KMS_LOG"
    fi
}

# Function to enable key rotation
enable_key_rotation() {
    local profile=$1

    log_info "Enabling key rotation for profile: $profile"

    local keys=$(aws kms list-keys --profile "$profile" --query 'Keys[].KeyId' --output text 2>/dev/null)

    for key_id in $keys; do
        # Check if rotation is enabled
        local rotation_enabled=$(aws kms get-key-rotation-status --profile "$profile" --key-id "$key_id" --query 'KeyRotationEnabled' --output text 2>/dev/null)

        if [ "$rotation_enabled" != "True" ]; then
            aws kms enable-key-rotation --profile "$profile" --key-id "$key_id" 2>/dev/null
            log_info "Key rotation enabled for: $key_id"
        fi
    done
}

# Function to check for KMS keys
list_kms_keys() {
    local profile=$1

    log_info "Listing KMS keys for profile: $profile"

    local keys=$(aws kms list-keys --profile "$profile" --query 'Keys[].KeyId' --output text 2>/dev/null)

    if [ -z "$keys" ]; then
        log_warning "No KMS keys found for profile: $profile"
    else
        for key_id in $keys; do
            local key_state=$(aws kms describe-key --profile "$profile" --key-id "$key_id" --query 'KeyMetadata.KeyState' --output text 2>/dev/null)
            log_info "Key: $key_id - State: $key_state"
        done
    fi
}

# Main function
run_kms_keys() {
    check_aws_cli

    log_info "Starting KMS keys setup..."

    for profile in "${AWS_PROFILES[@]}"; do
        if validate_profile "$profile"; then
            # Create common KMS keys
            create_kms_key "$profile" "cloudtrail-key" "CloudTrail Encryption Key"
            create_kms_key "$profile" "s3-encryption-key" "S3 Encryption Key"
            create_kms_key "$profile" "ebs-encryption-key" "EBS Encryption Key"
            create_kms_key "$profile" "rds-encryption-key" "RDS Encryption Key"

            enable_key_rotation "$profile"
            list_kms_keys "$profile"
        else
            log_error "Skipping profile $profile due to validation failure"
        fi
    done

    log_success "KMS keys setup completed. Results saved to: $KMS_LOG"
}

if [ "${BASH_SOURCE[0]}" == "${0}" ]; then
    run_kms_keys
fi