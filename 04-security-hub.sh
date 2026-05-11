#!/bin/bash
# Security Hub Security Script
# Enables Security Hub with security standards

source "$(dirname "$0")/00-config.sh"

SECURITYHUB_LOG="$LOG_DIR/securityhub_${TIMESTAMP}.log"

# Function to enable Security Hub
enable_security_hub() {
    local profile=$1

    log_info "Checking Security Hub status for profile: $profile"

    # Check if Security Hub is already enabled
    local hub=$(aws securityhub describe-hub --profile "$profile" 2>/dev/null)

    if [ $? -eq 0 ] && [ -n "$hub" ]; then
        log_info "Security Hub already enabled for profile: $profile"
    else
        # Enable Security Hub
        aws securityhub enable-security-hub --profile "$profile" 2>/dev/null

        if [ $? -eq 0 ]; then
            log_success "Security Hub enabled for profile: $profile"
            echo "$profile,ENABLED" >> "$SECURITYHUB_LOG"
        else
            log_error "Failed to enable Security Hub for profile: $profile"
            echo "$profile,ENABLE_FAILED" >> "$SECURITYHUB_LOG"
        fi
    fi
}

# Function to enable security standards
enable_security_standards() {
    local profile=$1

    log_info "Enabling security standards for profile: $profile"

    # Enable AWS Best Practices standard
    aws securityhub batch-enable-standards \
        --profile "$profile" \
        --standards-arn "arn:aws:securityhub:::ruleset/cis-aws-foundations-benchmark/v/1.2.0" \
        2>/dev/null

    aws securityhub batch-enable-standards \
        --profile "$profile" \
        --standards-arn "arn:aws:securityhub:::ruleset/aws-foundational-security-best-practices/v/1.0.0" \
        2>/dev/null

    if [ $? -eq 0 ]; then
        log_success "Security standards enabled for profile: $profile"
    else
        log_warning "Failed to enable some security standards for profile: $profile"
    fi
}

# Function to enable all standards in all regions
enable_security_hub_all_regions() {
    local profile=$1

    log_info "Enabling Security Hub in all regions for profile: $profile"

    local regions=$(aws ec2 describe-regions --profile "$profile" --query 'Regions[].RegionName' --output text 2>/dev/null)

    for region in $regions; do
        local hub=$(aws securityhub describe-hub --profile "$profile" --region "$region" 2>/dev/null)

        if [ $? -ne 0 ]; then
            aws securityhub enable-security-hub --profile "$profile" --region "$region" 2>/dev/null
            log_success "Security Hub enabled in $region for profile: $profile"
        else
            log_info "Security Hub already in $region for profile: $profile"
        fi
    done
}

# Main function
run_security_hub() {
    check_aws_cli

    log_info "Starting Security Hub setup..."

    for profile in "${AWS_PROFILES[@]}"; do
        if validate_profile "$profile"; then
            enable_security_hub "$profile"
            enable_security_standards "$profile"
        else
            log_error "Skipping profile $profile due to validation failure"
        fi
    done

    log_success "Security Hub setup completed. Results saved to: $SECURITYHUB_LOG"
}

if [ "${BASH_SOURCE[0]}" == "${0}" ]; then
    run_security_hub
fi