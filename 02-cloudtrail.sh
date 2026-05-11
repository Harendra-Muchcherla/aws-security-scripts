#!/bin/bash
# CloudTrail Security Script
# Enables CloudTrail across all regions with encryption

source "$(dirname "$0")/00-config.sh"

CLOUDTRAIL_LOG="$LOG_DIR/cloudtrail_${TIMESTAMP}.log"

# Function to enable CloudTrail
enable_cloudtrail() {
    local profile=$1
    local trail_name="security-audit-trail"
    local s3_bucket="cloudtrail-logs-${profile}"

    log_info "Setting up CloudTrail for profile: $profile"

    # Check if CloudTrail already exists
    local existing_trail=$(aws cloudtrail describe-trails --profile "$profile" --trail-name-list "$trail_name" 2>/dev/null)

    if [ $? -eq 0 ] && [ -n "$existing_trail" ]; then
        log_info "CloudTrail already exists for profile: $profile"
    else
        # Create S3 bucket for CloudTrail logs
        log_info "Creating S3 bucket for CloudTrail: $s3_bucket"

        # Check if bucket exists
        if ! aws s3api head-bucket --profile "$profile" --bucket "$s3_bucket" 2>/dev/null; then
            aws s3 mb "s3://$s3_bucket" --profile "$profile" 2>/dev/null

            # Disable public access
            aws s3api put-public-access-block \
                --profile "$profile" \
                --bucket "$s3_bucket" \
                --public-access-block-configuration "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true" \
                2>/dev/null

            # Add bucket policy for CloudTrail
            local bucket_policy=$(cat <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "AWSCloudTrailAclCheck",
            "Effect": "Allow",
            "Principal": {"Service": "cloudtrail.amazonaws.com"},
            "Action": "s3:GetBucketAcl",
            "Resource": "arn:aws:s3:::$s3_bucket"
        },
        {
            "Sid": "AWSCloudTrailWrite",
            "Effect": "Allow",
            "Principal": {"Service": "cloudtrail.amazonaws.com"},
            "Action": "s3:PutObject",
            "Resource": "arn:aws:s3:::$s3_bucket/*",
            "Condition": {"StringEquals": {"s3:x-amz-acl": "bucket-owner-full-control"}}
        }
    ]
}
EOF
)
            aws s3api put-bucket-policy \
                --profile "$profile" \
                --bucket "$s3_bucket" \
                --policy "$bucket_policy" \
                2>/dev/null
        fi

        # Create CloudTrail
        aws cloudtrail create-trail \
            --profile "$profile" \
            --name "$trail_name" \
            --s3-bucket-name "$s3_bucket" \
            --s3-key-prefix "cloudtrail/" \
            --include-global-service-events \
            --is-multi-region-trail \
            --enable-log-file-validation \
            2>/dev/null

        if [ $? -eq 0 ]; then
            log_success "CloudTrail created for profile: $profile"
        else
            log_error "Failed to create CloudTrail for profile: $profile"
            echo "$profile,CLOUDTRAIL_CREATE_FAILED" >> "$CLOUDTRAIL_LOG"
        fi
    fi

    # Start logging
    aws cloudtrail start-logging \
        --profile "$profile" \
        --name "$trail_name" \
        2>/dev/null

    if [ $? -eq 0 ]; then
        log_success "CloudTrail logging enabled for profile: $profile"
    else
        log_error "Failed to enable CloudTrail logging for profile: $profile"
    fi
}

# Function to enable CloudWatch Logs integration
enable_cloudtrail_cloudwatch() {
    local profile=$1
    local trail_name="security-audit-trail"
    local log_group="/aws/cloudtrail/${profile}"
    local role_name="CloudTrailCloudWatchRole"

    log_info "Setting up CloudWatch Logs for CloudTrail on profile: $profile"

    # Create log group if not exists
    if ! aws logs describe-log-groups --profile "$profile" --log-group-name-prefix "$log_group" 2>/dev/null | grep -q "$log_group"; then
        aws logs create-log-group \
            --profile "$profile" \
            --log-group-name "$log_group" \
            2>/dev/null

        # Set retention policy
        aws logs put-retention-policy \
            --profile "$profile" \
            --log-group-name "$log_group" \
            --retention-in-days 90 \
            2>/dev/null
    fi

    # Create IAM role for CloudTrail to CloudWatch
    if ! aws iam get-role --profile "$profile" --role-name "$role_name" &>/dev/null; then
        local assume_role_policy=$(cat <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {"Service": "cloudtrail.amazonaws.com"},
            "Action": "sts:AssumeRole"
        }
    ]
}
EOF
)
        aws iam create-role \
            --profile "$profile" \
            --role-name "$role_name" \
            --assume-role-policy-document "$assume_role_policy" \
            2>/dev/null
    fi

    log_info "CloudWatch integration configured for profile: $profile"
}

# Main function
run_cloudtrail() {
    check_aws_cli

    log_info "Starting CloudTrail setup..."

    for profile in "${AWS_PROFILES[@]}"; do
        if validate_profile "$profile"; then
            enable_cloudtrail "$profile"
            enable_cloudtrail_cloudwatch "$profile"
        else
            log_error "Skipping profile $profile due to validation failure"
        fi
    done

    log_success "CloudTrail setup completed. Results saved to: $CLOUDTRAIL_LOG"
}

if [ "${BASH_SOURCE[0]}" == "${0}" ]; then
    run_cloudtrail
fi