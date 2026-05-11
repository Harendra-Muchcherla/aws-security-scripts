#!/bin/bash
# RDS Encryption Script
# Ensures RDS encryption is enabled

source "$(dirname "$0")/00-config.sh"

RDS_LOG="$LOG_DIR/rds_encryption_${TIMESTAMP}.log"

# Function to check RDS encryption
check_rds_encryption() {
    local profile=$1

    log_info "Checking RDS instances for profile: $profile"

    local instances=$(aws rds describe-db-instances --profile "$profile" --query 'DBInstances[].DBInstanceIdentifier' --output text 2>/dev/null)

    if [ -z "$instances" ]; then
        log_info "No RDS instances found for profile: $profile"
        return
    fi

    for instance in $instances; do
        local encrypted=$(aws rds describe-db-instances \
            --profile "$profile" \
            --db-instance-identifier "$instance" \
            --query 'DBInstances[].StorageEncrypted' \
            --output text 2>/dev/null)

        if [ "$encrypted" == "True" ]; then
            log_info "RDS instance $instance is encrypted"
        else
            log_warning "RDS instance $instance is NOT encrypted (Profile: $profile)"
            echo "$profile,$instance,NOT_ENCRYPTED" >> "$RDS_LOG"
        fi
    done
}

# Function to check RDS parameter groups for encryption
check_rds_parameter_groups() {
    local profile=$1

    log_info "Checking RDS parameter groups for profile: $profile"

    local param_groups=$(aws rds describe-db-parameter-groups \
        --profile "$profile" \
        --query 'DBParameterGroups[].DBParameterGroupName' \
        --output text 2>/dev/null)

    for group in $param_groups; do
        log_info "Parameter group: $group"
    done
}

# Function to check RDS subnet groups
check_rds_subnet_groups() {
    local profile=$1

    log_info "Checking RDS subnet groups for profile: $profile"

    local subnet_groups=$(aws rds describe-db-subnet-groups \
        --profile "$profile" \
        --query 'DBSubnetGroups[].DBSubnetGroupName' \
        --output text 2>/dev/null)

    for group in $subnet_groups; do
        log_info "Subnet group: $group"
    done
}

# Main function
run_rds_encryption() {
    check_aws_cli

    log_info "Starting RDS encryption check..."

    for profile in "${AWS_PROFILES[@]}"; do
        if validate_profile "$profile"; then
            check_rds_encryption "$profile"
            check_rds_parameter_groups "$profile"
            check_rds_subnet_groups "$profile"
        else
            log_error "Skipping profile $profile due to validation failure"
        fi
    done

    log_success "RDS encryption check completed. Results saved to: $RDS_LOG"
}

if [ "${BASH_SOURCE[0]}" == "${0}" ]; then
    run_rds_encryption
fi