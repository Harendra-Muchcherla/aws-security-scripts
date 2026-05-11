#!/bin/bash
# S3 Public Access Block Script
# Blocks public access across all S3 buckets

source "$(dirname "$0")/00-config.sh"

S3_LOG="$LOG_DIR/s3_public_access_${TIMESTAMP}.log"

# Function to enable S3 Public Access Block at account level
enable_s3_public_access_block() {
    local profile=$1

    log_info "Enabling S3 Public Access Block for profile: $profile"

    # Check if block is already enabled
    local block_config=$(aws s3control get-public-access-block --profile "$profile" --account-id "$(aws sts get-caller-identity --profile "$profile" --query 'Account' --output text)" 2>/dev/null)

    if [ $? -eq 0 ] && [ -n "$block_config" ]; then
        log_info "S3 Public Access Block already enabled for profile: $profile"
    else
        # Enable Public Access Block at account level
        aws s3control put-public-access-block \
            --profile "$profile" \
            --account-id "$(aws sts get-caller-identity --profile "$profile" --query 'Account' --output text)" \
            --public-access-block-configuration "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true" \
            2>/dev/null

        if [ $? -eq 0 ]; then
            log_success "S3 Public Access Block enabled for profile: $profile"
            echo "$profile,ENABLED" >> "$S3_LOG"
        else
            log_error "Failed to enable S3 Public Access Block for profile: $profile"
            echo "$profile,FAILED" >> "$S3_LOG"
        fi
    fi
}

# Function to check for public S3 buckets
check_public_buckets() {
    local profile=$1

    log_info "Checking for public S3 buckets for profile: $profile"

    local buckets=$(aws s3api list-buckets --profile "$profile" --query 'Buckets[].Name' --output text 2>/dev/null)

    for bucket in $buckets; do
        # Check bucket policy for public access
        local policy=$(aws s3api get-bucket-policy --profile "$profile" --bucket "$bucket" --query 'Policy' --output text 2>/dev/null)

        if [ -n "$policy" ] && echo "$policy" | grep -q '"Principal":"\*"'; then
            log_warning "Bucket $bucket has public access (Profile: $profile)"
            echo "$profile,$bucket,PUBLIC" >> "$S3_LOG"
        fi

        # Check ACL for public access
        local acl=$(aws s3api get-bucket-acl --profile "$profile" --bucket "$bucket" --query 'Grants[?Grantee.URI==\"http://acs.amazonaws.com/groups/global/AllUsers\"]' --output text 2>/dev/null)

        if [ -n "$acl" ]; then
            log_warning "Bucket $bucket is accessible by AllUsers (Profile: $profile)"
            echo "$profile,$bucket,PUBLIC_ACL" >> "$S3_LOG"
        fi
    done
}

# Function to enable bucket versioning for audit
enable_bucket_versioning() {
    local profile=$1

    log_info "Enabling versioning for S3 buckets for profile: $profile"

    local buckets=$(aws s3api list-buckets --profile "$profile" --query 'Buckets[].Name' --output text 2>/dev/null)

    for bucket in $buckets; do
        aws s3api put-bucket-versioning \
            --profile "$profile" \
            --bucket "$bucket" \
            --versioning-configuration Status=Enabled \
            2>/dev/null

        if [ $? -eq 0 ]; then
            log_info "Versioning enabled for bucket: $bucket"
        fi
    done
}

# Main function
run_s3_public_access() {
    check_aws_cli

    log_info "Starting S3 Public Access Block setup..."

    for profile in "${AWS_PROFILES[@]}"; do
        if validate_profile "$profile"; then
            enable_s3_public_access_block "$profile"
            check_public_buckets "$profile"
            enable_bucket_versioning "$profile"
        else
            log_error "Skipping profile $profile due to validation failure"
        fi
    done

    log_success "S3 Public Access Block setup completed. Results saved to: $S3_LOG"
}

if [ "${BASH_SOURCE[0]}" == "${0}" ]; then
    run_s3_public_access
fi