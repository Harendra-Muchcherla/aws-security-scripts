# AWS Security Hardening Scripts

Shell scripts to implement AWS security controls across multiple AWS accounts.

## Overview

This repository contains modular shell scripts to enable security services and configurations across 30+ AWS accounts. Each script focuses on a specific security domain and can be run individually or orchestrated together.

## Features

- **Modular Design**: Individual scripts for each security category
- **Multi-Account Support**: Process multiple AWS accounts using CLI profiles
- **Logging**: All operations logged for audit purposes
- **Idempotent**: Safe to run multiple times (checks for existing resources)

## Prerequisites

1. AWS CLI installed and configured
2. AWS profiles set up for each account
3. Sufficient IAM permissions to enable security services

## Quick Start

1. Edit `00-config.sh` to add your AWS profiles:
   ```bash
   AWS_PROFILES=(
       "dev-account"
       "uat-account"
       "prod-account"
       # Add more accounts...
   )
   ```

2. Run all security scripts:
   ```bash
   cd /home/rocket/aws-security-scripts
   chmod +x *.sh
   ./run-all.sh
   ```

3. Or run individual scripts:
   ```bash
   ./run-all.sh iam          # IAM security
   ./run-all.sh cloudtrail   # CloudTrail
   ./run-all.sh guardduty    # GuardDuty
   ./run-all.sh security-hub # Security Hub
   # ... etc
   ```

## Scripts Overview

| Script | Description |
|--------|-------------|
| `00-config.sh` | Configuration and shared functions |
| `01-iam-security.sh` | IAM users, MFA, password policy |
| `02-cloudtrail.sh` | Enable CloudTrail across all regions |
| `03-guardduty.sh` | Enable GuardDuty |
| `04-security-hub.sh` | Enable Security Hub with standards |
| `05-config-recorder.sh` | Enable AWS Config recorder |
| `06-vpc-flow-logs.sh` | Enable VPC Flow Logs |
| `07-s3-public-access.sh` | Block S3 public access |
| `08-kms-keys.sh` | Create Customer Managed Keys |
| `09-ebs-encryption.sh` | Enable EBS encryption by default |
| `10-rds-encryption.sh` | Check RDS encryption status |
| `11-inspector.sh` | Enable Amazon Inspector |
| `12-patch-manager.sh` | Setup Systems Manager Patch Manager |
| `13-backup.sh` | Setup AWS Backup |
| `run-all.sh` | Master runner script |

## Usage Examples

```bash
# Run all security hardening
./run-all.sh all

# Run specific categories
./run-all.sh iam
./run-all.sh cloudtrail guardduty security-hub

# List configured profiles
./run-all.sh list

# Check-only mode (read-only, no changes)
./run-all.sh check
```

## Log Files

All scripts generate log files in the `logs/` directory:
- `iam_security_*.log`
- `cloudtrail_*.log`
- `guardduty_*.log`
- etc.

## Security Domains Covered

Based on the Redington AWS Security review:

1. **Identity & Access Management**
   - IAM users with MFA
   - Password policies
   - Access key rotation

2. **Logging & Monitoring**
   - CloudTrail (multi-region)
   - CloudWatch integration
   - VPC Flow Logs

3. **Threat Detection**
   - GuardDuty
   - Security Hub
   - Amazon Inspector

4. **Configuration**
   - AWS Config
   - AWS Backup

5. **Data Protection**
   - KMS encryption keys
   - EBS encryption by default
   - RDS encryption
   - S3 public access block

6. **Patch Management**
   - Systems Manager Patch Manager