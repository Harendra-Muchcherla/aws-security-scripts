#!/bin/bash
# Amazon Inspector Script
# Enables Amazon Inspector for vulnerability scanning

source "$(dirname "$0")/00-config.sh"

INSPECTOR_LOG="$LOG_DIR/inspector_${TIMESTAMP}.log"

# Function to enable Inspector
enable_inspector() {
    local profile=$1

    log_info "Checking Inspector status for profile: $profile"

    # Check if Inspector is enabled
    local inspector=$(aws inspector describe-findings --profile "$profile" --max-results 1 2>&1)

    if echo "$inspector" | grep -q "AccessDenied\|error"; then
        log_warning "Inspector access denied or not enabled for profile: $profile"
        echo "$profile,NOT_ENABLED" >> "$INSPECTOR_LOG"
    else
        log_info "Inspector is accessible for profile: $profile"
    fi
}

# Function to enable Inspector SCAN (new version)
enable_inspector_scan() {
    local profile=$1

    log_info "Checking Inspector Scan status for profile: $profile"

    # Check for Inspector Scan
    local scan=$(aws inspector2 list-coverage \
        --profile "$profile" \
        --max-results 1 2>/dev/null)

    if [ $? -eq 0 ]; then
        log_info "Inspector2 is available for profile: $profile"
    else
        log_warning "Inspector2 not available for profile: $profile"
    fi
}

# Main function
run_inspector() {
    check_aws_cli

    log_info "Starting Inspector check..."

    for profile in "${AWS_PROFILES[@]}"; do
        if validate_profile "$profile"; then
            enable_inspector "$profile"
            enable_inspector_scan "$profile"
        else
            log_error "Skipping profile $profile due to validation failure"
        fi
    done

    log_success "Inspector check completed. Results saved to: $INSPECTOR_LOG"
}

if [ "${BASH_SOURCE[0]}" == "${0}" ]; then
    run_inspector
fi