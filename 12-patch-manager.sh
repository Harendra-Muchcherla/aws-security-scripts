#!/bin/bash
# Patch Manager Script
# Sets up Systems Manager Patch Manager

source "$(dirname "$0")/00-config.sh"

PATCH_LOG="$LOG_DIR/patch_manager_${TIMESTAMP}.log"

# Function to create Patch Manager service role
create_patch_manager_role() {
    local profile=$1

    log_info "Creating Patch Manager service role for profile: $profile"

    # Check if role exists
    if aws iam get-role --profile "$profile" --role-name "AmazonEC2RoleforSSM" &>/dev/null; then
        log_info "Patch Manager role already exists for profile: $profile"
        return
    fi

    # Create role with managed policy
    local assume_policy=$(cat <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {"Service": "ec2.amazonaws.com"},
            "Action": "sts:AssumeRole"
        }
    ]
}
EOF
)

    aws iam create-role \
        --profile "$profile" \
        --role-name "AmazonEC2RoleforSSM" \
        --assume-role-policy-document "$assume_policy" \
        2>/dev/null

    # Attach managed policies
    aws iam attach-role-policy \
        --profile "$profile" \
        --role-name "AmazonEC2RoleforSSM" \
        --policy-arn "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore" \
        2>/dev/null

    aws iam attach-role-policy \
        --profile "$profile" \
        --role-name "AmazonEC2RoleforSSM" \
        --policy-arn "arn:aws:iam::aws:policy/AmazonSSMPatchAssociation" \
        2>/dev/null

    log_success "Patch Manager role created for profile: $profile"
}

# Function to create Patch Baseline
create_patch_baseline() {
    local profile=$1

    log_info "Creating Patch Baseline for profile: $profile"

    # Create AWS-Default Patch Baseline
    local baseline=$(aws ssm describe-patch-baselines \
        --profile "$profile" \
        --filters "Key=Name,Values=AWS-DefaultWindowsPatchBaseline" \
        2>/dev/null)

    if [ $? -eq 0 ]; then
        log_info "Default Patch Baseline already exists for profile: $profile"
    else
        log_info "Using default patch baselines provided by AWS"
    fi
}

# Function to create Patch Group
create_patch_group() {
    local profile=$1
    local patch_group=${2:-"production"}

    log_info "Creating Patch Group: $patch_group for profile: $profile"

    # Register Patch Group with Patch Baseline
    aws ssm register-default-patch-baseline \
        --profile "$profile" \
        --baseline-arn "arn:aws:ssm:${DEFAULT_REGION}::patchgroup/patch-group" \
        2>/dev/null || true

    log_info "Patch Group registered for profile: $profile"
}

# Function to setup maintenance window
setup_maintenance_window() {
    local profile=$1

    log_info "Setting up Patch Maintenance Window for profile: $profile"

    local window_name="security-patching-window"
    local cron="cron(0 22 ? * SUN *)"

    # Check if window exists
    local existing=$(aws ssm describe-maintenance-windows \
        --profile "$profile" \
        --filters "Key=Name,Values=$window_name" \
        --query 'WindowIdentifications[0].WindowId' \
        --output text 2>/dev/null)

    if [ -n "$existing" ]; then
        log_info "Maintenance window already exists for profile: $profile"
        return
    fi

    # Create maintenance window
    aws ssm create-maintenance-window \
        --profile "$profile" \
        --name "$window_name" \
        --schedule "$cron" \
        --duration 4 \
        --cutoff 1 \
        --timezone "America/New_York" \
        2>/dev/null

    log_success "Maintenance window created for profile: $profile"
}

# Main function
run_patch_manager() {
    check_aws_cli

    log_info "Starting Patch Manager setup..."

    for profile in "${AWS_PROFILES[@]}"; do
        if validate_profile "$profile"; then
            create_patch_manager_role "$profile"
            create_patch_baseline "$profile"
            create_patch_group "$profile"
            setup_maintenance_window "$profile"
        else
            log_error "Skipping profile $profile due to validation failure"
        fi
    done

    log_success "Patch Manager setup completed. Results saved to: $PATCH_LOG"
}

if [ "${BASH_SOURCE[0]}" == "${0}" ]; then
    run_patch_manager
fi