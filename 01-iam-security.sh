#!/bin/bash
# IAM Security Hardening Script
# Enables MFA, configures password policy, reviews IAM users

source "$(dirname "$0")/00-config.sh"

IAM_SECURITY_LOG="$LOG_DIR/iam_security_${TIMESTAMP}.log"

# Function to enable MFA for all IAM users
enable_mfa_for_users() {
    local profile=$1
    log_info "Checking IAM users for MFA on profile: $profile"

    # Get list of IAM users
    local users=$(aws iam list-users --profile "$profile" --query 'Users[].UserName' --output text 2>/dev/null)

    if [ -z "$users" ]; then
        log_warning "No IAM users found for profile: $profile"
        return
    fi

    for user in $users; do
        # Check if user has MFA enabled
        local mfa=$(aws iam list-mfa-devices --profile "$profile" --user-name "$user" --query 'MFADevices[].SerialNumber' --output text 2>/dev/null)

        if [ -z "$mfa" ]; then
            log_warning "User $user does not have MFA enabled (Profile: $profile)"
            echo "$profile,$user,NO_MFA" >> "$IAM_SECURITY_LOG"
        else
            log_info "User $user has MFA enabled"
        fi
    done
}

# Function to configure password policy
configure_password_policy() {
    local profile=$1
    log_info "Configuring password policy for profile: $profile"

    aws iam update-account-password-policy \
        --profile "$profile" \
        --minimum-password-length 14 \
        --require-uppercase-characters \
        --require-lowercase-characters \
        --require-numbers \
        --require-symbols \
        --max-password-age 90 \
        --password-reuse-prevention 24 \
        --allow-users-to-change-password \
        2>/dev/null

    if [ $? -eq 0 ]; then
        log_success "Password policy updated for profile: $profile"
    else
        log_error "Failed to update password policy for profile: $profile"
    fi
}

# Function to check for unused access keys
check_unused_access_keys() {
    local profile=$1
    log_info "Checking for unused access keys on profile: $profile"

    local users=$(aws iam list-users --profile "$profile" --query 'Users[].UserName' --output text 2>/dev/null)

    for user in $users; do
        local keys=$(aws iam list-access-keys --profile "$profile" --user-name "$user" --query 'AccessKeyMetadata[].AccessKeyId' --output text 2>/dev/null)

        for key in $keys; do
            local last_used=$(aws iam get-access-key-last-used --profile "$profile" --access-key-id "$key" --query 'AccessKeyLastUsed.LastUsedDate' --output text 2>/dev/null)

            if [ "$last_used" == "N/A" ] || [ -z "$last_used" ]; then
                log_warning "Access key $key for user $user has never been used (Profile: $profile)"
                echo "$profile,$user,$key,NEVER_USED" >> "$IAM_SECURITY_LOG"
            fi
        done
    done
}

# Function to check IAM password policy
check_password_policy() {
    local profile=$1
    log_info "Checking password policy for profile: $profile"

    local policy=$(aws iam get-account-password-policy --profile "$profile" 2>/dev/null)

    if [ $? -ne 0 ]; then
        log_warning "No password policy configured for profile: $profile"
        echo "$profile,NO_PASSWORD_POLICY" >> "$IAM_SECURITY_LOG"
    else
        log_info "Password policy exists for profile: $profile"
    fi
}

# Main function to run all IAM security checks
run_iam_security() {
    check_aws_cli

    log_info "Starting IAM Security checks..."

    for profile in "${AWS_PROFILES[@]}"; do
        if validate_profile "$profile"; then
            check_password_policy "$profile"
            configure_password_policy "$profile"
            enable_mfa_for_users "$profile"
            check_unused_access_keys "$profile"
        else
            log_error "Skipping profile $profile due to validation failure"
        fi
    done

    log_success "IAM Security checks completed. Results saved to: $IAM_SECURITY_LOG"
}

# Run if executed directly
if [ "${BASH_SOURCE[0]}" == "${0}" ]; then
    run_iam_security
fi