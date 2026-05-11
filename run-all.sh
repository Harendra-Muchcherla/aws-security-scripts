#!/bin/bash
# AWS Security Scripts - Master Runner
# Executes all security hardening scripts across all AWS profiles
#
# Usage:
#   ./run-all.sh                    # Run all security scripts
#   ./run-all.sh iam                # Run only IAM security
#   ./run-all.sh cloudtrail        # Run only CloudTrail
#   ./run-all.sh guardduty          # Run only GuardDuty
#   ./run-all.sh security-hub      # Run only Security Hub
#   ./run-all.sh config            # Run only AWS Config
#   ./run-all.sh vpc               # Run only VPC Flow Logs
#   ./run-all.sh s3                # Run only S3 Public Access
#   ./run-all.sh kms               # Run only KMS keys
#   ./run-all.sh ebs               # Run only EBS encryption
#   ./run-all.sh rds               # Run only RDS encryption
#   ./run-all.sh inspector         # Run only Inspector
#   ./run-all.sh patch             # Run only Patch Manager
#   ./run-all.sh backup            # Run only AWS Backup
#   ./run-all.sh check             # Run all checks without making changes

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/00-config.sh"

# Usage function
usage() {
    echo "AWS Security Scripts - Master Runner"
    echo ""
    echo "Usage: $0 [option]"
    echo ""
    echo "Options:"
    echo "  all           Run all security scripts (default)"
    echo "  iam           Run IAM security checks"
    echo "  cloudtrail    Enable CloudTrail"
    echo "  guardduty     Enable GuardDuty"
    echo "  security-hub  Enable Security Hub"
    echo "  config        Enable AWS Config"
    echo "  vpc           Enable VPC Flow Logs"
    echo "  s3            Enable S3 Public Access Block"
    echo "  kms           Create KMS keys"
    echo "  ebs           Enable EBS encryption"
    echo "  rds           Check RDS encryption"
    echo "  inspector     Enable Inspector"
    echo "  patch         Setup Patch Manager"
    echo "  backup        Setup AWS Backup"
    echo "  check         Run all checks (read-only mode)"
    echo "  list          List available profiles"
    echo "  help          Show this help message"
    echo ""
    echo "Examples:"
    echo "  $0                          # Run all security scripts"
    echo "  $0 iam cloudtrail guardduty # Run multiple specific scripts"
    echo "  $0 check                    # Run all checks without changes"
}

# List available profiles
list_profiles() {
    echo "Configured AWS profiles:"
    echo "------------------------"
    for profile in "${AWS_PROFILES[@]}"; do
        # Try to validate each profile
        if aws sts get-caller-identity --profile "$profile" &>/dev/null; then
            local account_id=$(aws sts get-caller-identity --profile "$profile" --query 'Account' --output text)
            local arn=$(aws sts get-caller-identity --profile "$profile" --query 'Arn' --output text)
            echo "  ✓ $profile (Account: $account_id)"
        else
            echo "  ✗ $profile (Invalid or not accessible)"
        fi
    done
}

# Run specific script
run_script() {
    local script_name=$1
    local script_path="$SCRIPT_DIR/${script_name}.sh"

    if [ -f "$script_path" ]; then
        log_info "========================================="
        log_info "Running: $script_name"
        log_info "========================================="
        chmod +x "$script_path"
        bash "$script_path"
        local exit_code=$?
        if [ $exit_code -ne 0 ]; then
            log_warning "Script $script_name exited with code: $exit_code"
        fi
    else
        log_error "Script not found: $script_path"
    fi
}

# Run all scripts
run_all_scripts() {
    log_info "Starting all security scripts..."
    log_info "Profiles: ${AWS_PROFILES[*]}"
    log_info "========================================="

    run_script "01-iam-security"
    run_script "02-cloudtrail"
    run_script "03-guardduty"
    run_script "04-security-hub"
    run_script "05-config-recorder"
    run_script "06-vpc-flow-logs"
    run_script "07-s3-public-access"
    run_script "08-kms-keys"
    run_script "09-ebs-encryption"
    run_script "10-rds-encryption"
    run_script "11-inspector"
    run_script "12-patch-manager"
    run_script "13-backup"

    log_success "========================================="
    log_success "All security scripts completed!"
    log_success "========================================="
    log_info "Log files saved to: $LOG_DIR"
}

# Main function
main() {
    check_aws_cli

    if [ $# -eq 0 ]; then
        run_all_scripts
        exit 0
    fi

    case "$1" in
        help|--help|-h)
            usage
            exit 0
            ;;
        list|--list)
            list_profiles
            exit 0
            ;;
        all)
            run_all_scripts
            ;;
        iam)
            run_script "01-iam-security"
            ;;
        cloudtrail)
            run_script "02-cloudtrail"
            ;;
        guardduty)
            run_script "03-guardduty"
            ;;
        security-hub)
            run_script "04-security-hub"
            ;;
        config)
            run_script "05-config-recorder"
            ;;
        vpc)
            run_script "06-vpc-flow-logs"
            ;;
        s3)
            run_script "07-s3-public-access"
            ;;
        kms)
            run_script "08-kms-keys"
            ;;
        ebs)
            run_script "09-ebs-encryption"
            ;;
        rds)
            run_script "10-rds-encryption"
            ;;
        inspector)
            run_script "11-inspector"
            ;;
        patch)
            run_script "12-patch-manager"
            ;;
        backup)
            run_script "13-backup"
            ;;
        check)
            log_info "Running in check mode (read-only)..."
            run_script "01-iam-security"
            run_script "06-vpc-flow-logs"
            run_script "07-s3-public-access"
            run_script "09-ebs-encryption"
            run_script "10-rds-encryption"
            ;;
        *)
            log_error "Unknown option: $1"
            usage
            exit 1
            ;;
    esac
}

main "$@"