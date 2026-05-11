#!/bin/bash
# GuardDuty Security Script
# Enables GuardDuty across all regions

source "$(dirname "$0")/00-config.sh"

GUARDDUTY_LOG="$LOG_DIR/guardduty_${TIMESTAMP}.log"

# Function to enable GuardDuty
enable_guardduty() {
    local profile=$1

    log_info "Checking GuardDuty status for profile: $profile"

    # Get GuardDuty detector ID
    local detector_id=$(aws guardduty list-detectors --profile "$profile" --query 'DetectorIds[0]' --output text 2>/dev/null)

    if [ -n "$detector_id" ] && [ "$detector_id" != "None" ]; then
        log_info "GuardDuty already enabled for profile: $profile (Detector: $detector_id)"
    else
        # Enable GuardDuty
        local result=$(aws guardduty create-detector --profile "$profile" --enable --finding-priority 5 --data-sources "{\"s3Logs\":{\"enable\":true}}" 2>/dev/null)
        detector_id=$(echo "$result" | jq -r '.DetectorId')

        if [ -n "$detector_id" ] && [ "$detector_id" != "null" ]; then
            log_success "GuardDuty enabled for profile: $profile (Detector: $detector_id)"
            echo "$profile,$detector_id" >> "$GUARDDUTY_LOG"
        else
            log_error "Failed to enable GuardDuty for profile: $profile"
            echo "$profile,ENABLE_FAILED" >> "$GUARDDUTY_LOG"
        fi
    fi
}

# Function to enable GuardDuty for all regions
enable_guardduty_all_regions() {
    local profile=$1

    log_info "Enabling GuardDuty in all regions for profile: $profile"

    local regions=$(aws ec2 describe-regions --profile "$profile" --query 'Regions[].RegionName' --output text 2>/dev/null)

    for region in $regions; do
        local detector_id=$(aws guardduty list-detectors --profile "$profile" --region "$region" --query 'DetectorIds[0]' --output text 2>/dev/null)

        if [ -z "$detector_id" ] || [ "$detector_id" == "None" ]; then
            aws guardduty create-detector \
                --profile "$profile" \
                --region "$region" \
                --enable \
                --finding-priority 5 \
                --data-sources "{\"s3Logs\":{\"enable\":true}}" \
                2>/dev/null

            if [ $? -eq 0 ]; then
                log_success "GuardDuty enabled in $region for profile: $profile"
            else
                log_warning "Failed to enable GuardDuty in $region for profile: $profile"
            fi
        else
            log_info "GuardDuty already enabled in $region for profile: $profile"
        fi
    done
}

# Function to enable GuardDuty administrator
enable_guardduty_administrator() {
    local admin_profile=$1
    local member_profiles=("${@:2}")

    log_info "Setting up GuardDuty administrator for profile: $admin_profile"

    # Get admin detector ID
    local admin_detector=$(aws guardduty list-detectors --profile "$admin_profile" --query 'DetectorIds[0]' --output text 2>/dev/null)

    if [ -z "$admin_detector" ]; then
        log_error "GuardDuty not enabled for admin profile: $admin_profile"
        return
    fi

    for member_profile in "${member_profiles[@]}"; do
        # Get member detector ID
        local member_detector=$(aws guardduty list-detectors --profile "$member_profile" --query 'DetectorIds[0]' --output text 2>/dev/null)

        if [ -n "$member_detector" ]; then
            # Invite member to administrator
            aws guardduty invite-members \
                --profile "$admin_profile" \
                --detector-id "$admin_detector" \
                --account-ids "$(aws sts get-caller-identity --profile "$member_profile" --query 'Account' --output text)" \
                2>/dev/null

            log_info "Invited member: $member_profile"
        fi
    done
}

# Main function
run_guardduty() {
    check_aws_cli

    log_info "Starting GuardDuty setup..."

    for profile in "${AWS_PROFILES[@]}"; do
        if validate_profile "$profile"; then
            enable_guardduty "$profile"
        else
            log_error "Skipping profile $profile due to validation failure"
        fi
    done

    log_success "GuardDuty setup completed. Results saved to: $GUARDDUTY_LOG"
}

if [ "${BASH_SOURCE[0]}" == "${0}" ]; then
    run_guardduty
fi