#!/bin/bash
# AWS Config Recorder Script
# Enables AWS Config across all regions

source "$(dirname "$0")/00-config.sh"

CONFIG_LOG="$LOG_DIR/config_recorder_${TIMESTAMP}.log"

# Function to enable AWS Config
enable_aws_config() {
    local profile=$1
    local config_role="AWSConfigRole"

    log_info "Setting up AWS Config for profile: $profile"

    # Create IAM role for AWS Config
    if ! aws iam get-role --profile "$profile" --role-name "$config_role" &>/dev/null; then
        local assume_role_policy=$(cat <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {"Service": "config.amazonaws.com"},
            "Action": "sts:AssumeRole"
        }
    ]
}
EOF
)
        local role_policy=$(cat <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "s3:GetBucketAcl",
                "s3:PutObject"
            ],
            "Resource": [
                "arn:aws:s3:::aws-config-*"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "logs:CreateLogGroup",
                "logs:CreateLogStream",
                "logs:PutLogEvents"
            ],
            "Resource": "arn:aws:logs:*:*:*"
        }
    ]
}
EOF
)
        aws iam create-role \
            --profile "$profile" \
            --role-name "$config_role" \
            --assume-role-policy-document "$assume_role_policy" \
            2>/dev/null

        aws iam put-role-policy \
            --profile "$profile" \
            --role-name "$config_role" \
            --policy-name "AWSConfigRolePolicy" \
            --policy-document "$role_policy" \
            2>/dev/null
    fi

    # Get role ARN
    local role_arn=$(aws iam get-role --profile "$profile" --role-name "$config_role" --query 'Role.Arn' --output text 2>/dev/null)

    # Create S3 bucket for Config if not exists
    local s3_bucket="aws-config-${profile}-${AWS_ACCOUNT_ID}"
    if ! aws s3api head-bucket --profile "$profile" --bucket "$s3_bucket" 2>/dev/null; then
        aws s3 mb "s3://$s3_bucket" --profile "$profile" 2>/dev/null
        aws s3api put-public-access-block \
            --profile "$profile" \
            --bucket "$s3_bucket" \
            --public-access-block-configuration "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true" \
            2>/dev/null
    fi

    # Enable Config recorder
    local recorder_name="default"

    aws configservice put-configuration-recorder \
        --profile "$profile" \
        --configuration-recorder "{\"name\":\"$recorder_name\",\"roleARN\":\"$role_arn\",\"recordingGroup\":{\"allResources\":true}}" \
        2>/dev/null

    # Enable delivery channel
    aws configservice put-delivery-channel \
        --profile "$profile" \
        --delivery-channel "{\"name\":\"default\",\"s3BucketName\":\"$s3_bucket\",\"configSnapshotDeliveryProperties\":{\"deliveryFrequency\":\"One_Hour\"}}" \
        2>/dev/null

    # Start recorder
    aws configservice start-configuration-recorder \
        --profile "$profile" \
        --configuration-recorder-name "$recorder_name" \
        2>/dev/null

    if [ $? -eq 0 ]; then
        log_success "AWS Config enabled for profile: $profile"
        echo "$profile,ENABLED" >> "$CONFIG_LOG"
    else
        log_error "Failed to enable AWS Config for profile: $profile"
        echo "$profile,ENABLE_FAILED" >> "$CONFIG_LOG"
    fi
}

# Function to enable AWS Config in all regions
enable_aws_config_all_regions() {
    local profile=$1

    log_info "Enabling AWS Config in all regions for profile: $profile"

    local regions=$(aws ec2 describe-regions --profile "$profile" --query 'Regions[].RegionName' --output text 2>/dev/null)

    for region in $regions; do
        enable_aws_config "$profile" "$region"
    done
}

# Main function
run_aws_config() {
    check_aws_cli

    log_info "Starting AWS Config setup..."

    for profile in "${AWS_PROFILES[@]}"; do
        if validate_profile "$profile"; then
            enable_aws_config "$profile"
        else
            log_error "Skipping profile $profile due to validation failure"
        fi
    done

    log_success "AWS Config setup completed. Results saved to: $CONFIG_LOG"
}

if [ "${BASH_SOURCE[0]}" == "${0}" ]; then
    run_aws_config
fi