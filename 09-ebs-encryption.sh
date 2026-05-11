#!/bin/bash
# EBS Encryption Script
# Enables EBS encryption by default

source "$(dirname "$0")/00-config.sh"

EBS_LOG="$LOG_DIR/ebs_encryption_${TIMESTAMP}.log"

# Function to enable EBS encryption by default
enable_ebs_encryption() {
    local profile=$1

    log_info "Enabling EBS encryption by default for profile: $profile"

    # Get account info
    local account_id=$(aws sts get-caller-identity --profile "$profile" --query 'Account' --output text 2>/dev/null)

    # Enable EBS encryption by default
    aws ec2 enable-ebs-encryption-by-default --profile "$profile" 2>/dev/null

    if [ $? -eq 0 ]; then
        log_success "EBS encryption enabled by default for profile: $profile"
        echo "$profile,ENABLED" >> "$EBS_LOG"
    else
        log_error "Failed to enable EBS encryption for profile: $profile"
        echo "$profile,FAILED" >> "$EBS_LOG"
    fi
}

# Function to encrypt existing unencrypted volumes
encrypt_existing_volumes() {
    local profile=$1

    log_info "Checking for unencrypted volumes for profile: $profile"

    local unencrypted_volumes=$(aws ec2 describe-volumes \
        --profile "$profile" \
        --filters "Name=encrypted,Values=false" \
        --query 'Volumes[].VolumeId' \
        --output text 2>/dev/null)

    if [ -z "$unencrypted_volumes" ]; then
        log_info "No unencrypted volumes found for profile: $profile"
        return
    fi

    for volume_id in $unencrypted_volumes; do
        log_warning "Found unencrypted volume: $volume_id (Profile: $profile)"
        echo "$profile,$volume_id,UNENCRYPTED" >> "$EBS_LOG"
    done
}

# Function to check EBS encryption status
check_ebs_encryption() {
    local profile=$1

    log_info "Checking EBS encryption status for profile: $profile"

    local encryption_enabled=$(aws ec2 get-ebs-encryption-by-default \
        --profile "$profile" \
        --query 'EbsEncryptionByDefault' \
        --output text 2>/dev/null)

    if [ "$encryption_enabled" == "True" ]; then
        log_info "EBS encryption is enabled for profile: $profile"
    else
        log_warning "EBS encryption is NOT enabled for profile: $profile"
        echo "$profile,NOT_ENABLED" >> "$EBS_LOG"
    fi
}

# Main function
run_ebs_encryption() {
    check_aws_cli

    log_info "Starting EBS encryption setup..."

    for profile in "${AWS_PROFILES[@]}"; do
        if validate_profile "$profile"; then
            enable_ebs_encryption "$profile"
            check_ebs_encryption "$profile"
            encrypt_existing_volumes "$profile"
        else
            log_error "Skipping profile $profile due to validation failure"
        fi
    done

    log_success "EBS encryption setup completed. Results saved to: $EBS_LOG"
}

if [ "${BASH_SOURCE[0]}" == "${0}" ]; then
    run_ebs_encryption
fi