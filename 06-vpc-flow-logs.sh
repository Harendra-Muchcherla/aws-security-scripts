#!/bin/bash
# VPC Flow Logs Script
# Enables VPC Flow Logs for all VPCs

source "$(dirname "$0")/00-config.sh"

VPC_LOG="$LOG_DIR/vpc_flowlogs_${TIMESTAMP}.log"

# Function to enable VPC Flow Logs
enable_vpc_flow_logs() {
    local profile=$1

    log_info "Checking VPCs for profile: $profile"

    # Get all VPCs
    local vpcs=$(aws ec2 describe-vpcs --profile "$profile" --query 'Vpcs[].VpcId' --output text 2>/dev/null)

    if [ -z "$vpcs" ]; then
        log_warning "No VPCs found for profile: $profile"
        return
    fi

    # Get account ID
    local account_id=$(aws sts get-caller-identity --profile "$profile" --query 'Account' --output text 2>/dev/null)
    local region=$(aws configure get region --profile "$profile" 2>/dev/null)
    [ -z "$region" ] && region="$DEFAULT_REGION"

    # Create S3 bucket for Flow Logs if not exists
    local s3_bucket="vpc-flow-logs-${account_id}-${region}"

    if ! aws s3api head-bucket --profile "$profile" --bucket "$s3_bucket" 2>/dev/null; then
        aws s3 mb "s3://$s3_bucket" --profile "$profile" 2>/dev/null
        aws s3api put-public-access-block \
            --profile "$profile" \
            --bucket "$s3_bucket" \
            --public-access-block-configuration "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true" \
            2>/dev/null

        # Add bucket policy for Flow Logs
        local bucket_policy=$(cat <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "AWSLogDeliveryWrite",
            "Effect": "Allow",
            "Principal": {"Service": "delivery.logs.amazonaws.com"},
            "Action": "s3:PutObject",
            "Resource": "arn:aws:s3:::$s3_bucket/*",
            "Condition": {"StringEquals": {"s3:x-amz-acl": "bucket-owner-full-control"}}
        },
        {
            "Sid": "AWSLogDeliveryAclCheck",
            "Effect": "Allow",
            "Principal": {"Service": "delivery.logs.amazonaws.com"},
            "Action": "s3:GetBucketAcl",
            "Resource": "arn:aws:s3:::$s3_bucket"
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

    for vpc_id in $vpcs; do
        log_info "Processing VPC: $vpc_id"

        # Check if Flow Logs already exist
        local existing_flow_log=$(aws ec2 describe-flow-logs --profile "$profile" --filter "Name=vpc-id,Values=$vpc_id" --query 'FlowLogs[0].FlowLogId' --output text 2>/dev/null)

        if [ -n "$existing_flow_log" ] && [ "$existing_flow_log" != "None" ]; then
            log_info "Flow Logs already exist for VPC $vpc_id"
            continue
        fi

        # Create Flow Log
        aws ec2 create-flow-logs \
            --profile "$profile" \
            --resource-type VPC \
            --resource-ids "$vpc_id" \
            --traffic-type ALL \
            --log-destination-type s3 \
            --log-destination "arn:aws:s3:::$s3_bucket/vpc-flow-logs" \
            --max-aggregation-interval 60 \
            2>/dev/null

        if [ $? -eq 0 ]; then
            log_success "Flow Logs enabled for VPC $vpc_id"
            echo "$profile,$vpc_id,ENABLED" >> "$VPC_LOG"
        else
            log_error "Failed to enable Flow Logs for VPC $vpc_id"
            echo "$profile,$vpc_id,FAILED" >> "$VPC_LOG"
        fi
    done
}

# Main function
run_vpc_flow_logs() {
    check_aws_cli

    log_info "Starting VPC Flow Logs setup..."

    for profile in "${AWS_PROFILES[@]}"; do
        if validate_profile "$profile"; then
            enable_vpc_flow_logs "$profile"
        else
            log_error "Skipping profile $profile due to validation failure"
        fi
    done

    log_success "VPC Flow Logs setup completed. Results saved to: $VPC_LOG"
}

if [ "${BASH_SOURCE[0]}" == "${0}" ]; then
    run_vpc_flow_logs
fi