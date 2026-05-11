#!/bin/bash
# AWS Backup Script
# Sets up AWS Backup for centralized backup management

source "$(dirname "$0")/00-config.sh"

BACKUP_LOG="$LOG_DIR/backup_${TIMESTAMP}.log"

# Function to enable AWS Backup
enable_aws_backup() {
    local profile=$1

    log_info "Checking AWS Backup status for profile: $profile"

    # Check if backup vault exists
    local vaults=$(aws backup list-backup-vaults \
        --profile "$profile" \
        --query 'BackupVaultList[].BackupVaultName' \
        --output text 2>/dev/null)

    if [ -z "$vaults" ]; then
        log_info "No backup vaults found for profile: $profile"
    else
        log_info "Existing backup vaults: $vaults"
    fi
}

# Function to create backup vault
create_backup_vault() {
    local profile=$1
    local vault_name="security-backup-vault"

    log_info "Creating backup vault for profile: $profile"

    # Check if vault exists
    if aws backup describe-backup-vault \
        --profile "$profile" \
        --backup-vault-name "$vault_name" \
        2>/dev/null; then
        log_info "Backup vault $vault_name already exists"
    else
        # Create KMS key for backup encryption
        local account_id=$(aws sts get-caller-identity --profile "$profile" --query 'Account' --output text 2>/dev/null)
        local key_id=$(aws kms create-key \
            --profile "$profile" \
            --description "AWS Backup Encryption Key" \
            --key-usage ENCRYPT_DECRYPT \
            --origin AWS_KMS \
            --query 'KeyMetadata.KeyId' \
            --output text 2>/dev/null)

        # Create backup vault
        aws backup create-backup-vault \
            --profile "$profile" \
            --backup-vault-name "$vault_name" \
            --encryption-server-side-encryption-key-id "$key_id" \
            2>/dev/null

        if [ $? -eq 0 ]; then
            log_success "Backup vault created: $vault_name"
            echo "$profile,$vault_name" >> "$BACKUP_LOG"
        else
            log_error "Failed to create backup vault for profile: $profile"
        fi
    fi
}

# Function to create backup plan
create_backup_plan() {
    local profile=$1
    local plan_name="daily-backup-plan"

    log_info "Creating backup plan for profile: $profile"

    # Check if plan exists
    local existing_plan=$(aws backup list-backup-plans \
        --profile "$profile" \
        --query 'BackupPlanList[?BackupPlan.BackupPlanName==`'$plan_name'`].BackupPlanId' \
        --output text 2>/dev/null)

    if [ -n "$existing_plan" ]; then
        log_info "Backup plan $plan_name already exists"
        return
    fi

    # Create backup plan
    local plan_json=$(cat <<EOF
{
    "BackupPlan": {
        "BackupPlanName": "$plan_name",
        "Rules": [
            {
                "RuleName": "daily-backup-rule",
                "TargetBackupVaultName": "security-backup-vault",
                "ScheduleExpression": "cron(0 5 ? * * *)",
                "StartWindowMinutes": 60,
                "CompletionWindowMinutes": 180,
                "CopyActions": [],
                "Lifecycle": {
                    "MoveToColdStorageAfterDays": 30,
                    "DeleteAfterDays": 365
                }
            }
        ]
    }
}
EOF
)

    aws backup create-backup-plan \
        --profile "$profile" \
        --backup-plan "$plan_json" \
        2>/dev/null

    if [ $? -eq 0 ]; then
        log_success "Backup plan created: $plan_name"
        echo "$profile,$plan_name" >> "$BACKUP_LOG"
    else
        log_error "Failed to create backup plan for profile: $profile"
    fi
}

# Function to assign resources to backup plan
assign_resources_to_backup() {
    local profile=$1
    local plan_name="daily-backup-plan"

    log_info "Assigning resources to backup plan for profile: $profile"

    # Get plan ID
    local plan_id=$(aws backup list-backup-plans \
        --profile "$profile" \
        --query 'BackupPlanList[?BackupPlan.BackupPlanName==`'$plan_name'`].BackupPlanId' \
        --output text 2>/dev/null)

    if [ -z "$plan_id" ]; then
        log_warning "Backup plan not found, skipping resource assignment"
        return
    fi

    # Get account ID
    local account_id=$(aws sts get-caller-identity --profile "$profile" --query 'Account' --output text 2>/dev/null)

    # Create selection
    local selection_json=$(cat <<EOF
{
    "SelectionName": "all-resources",
    "IamRoleArn": "arn:aws:iam::${account_id}:role/aws-backup-role",
    "Resources": {
        "ResourceType": ["EFS", "EC2", "RDS", "DYNAMODB"]
    }
}
EOF
)

    aws backup create-backup-selection \
        --profile "$profile" \
        --backup-plan-id "$plan_id" \
        --backup-selection "$selection_json" \
        2>/dev/null

    log_info "Resource assignment configured for profile: $profile"
}

# Main function
run_aws_backup() {
    check_aws_cli

    log_info "Starting AWS Backup setup..."

    for profile in "${AWS_PROFILES[@]}"; do
        if validate_profile "$profile"; then
            enable_aws_backup "$profile"
            create_backup_vault "$profile"
            create_backup_plan "$profile"
            assign_resources_to_backup "$profile"
        else
            log_error "Skipping profile $profile due to validation failure"
        fi
    done

    log_success "AWS Backup setup completed. Results saved to: $BACKUP_LOG"
}

if [ "${BASH_SOURCE[0]}" == "${0}" ]; then
    run_aws_backup
fi