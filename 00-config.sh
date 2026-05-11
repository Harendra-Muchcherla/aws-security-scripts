#!/bin/bash
# AWS Security Scripts Configuration
# Add your AWS profiles below (one per line)

# Array of AWS profiles to process
AWS_PROFILES=(
    "infimatrix-dev"
    "infimatrix-uat"
    "infimatrix-prod"
    # Add more profiles here for additional accounts
    # "account-4-profile"
    # "account-5-profile"
)

# Default region
DEFAULT_REGION="ap-south-1"

# Log directory
LOG_DIR="/home/rocket/aws-security-scripts/logs"

# Create log directory if it doesn't exist
mkdir -p "$LOG_DIR"

# Timestamp for log files
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Logging function
log() {
    local level=$1
    local message=$2
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo -e "${timestamp} [$level] $message"
}

log_info() { log "INFO" "$1"; }
log_success() { log "${GREEN}SUCCESS${NC}" "$1"; }
log_warning() { log "${YELLOW}WARNING${NC}" "$1"; }
log_error() { log "${RED}ERROR${NC}" "$1"; }

# Check if AWS CLI is installed
check_aws_cli() {
    if ! command -v aws &> /dev/null; then
        log_error "AWS CLI is not installed. Please install it first."
        exit 1
    fi
}

# Validate AWS profile
validate_profile() {
    local profile=$1
    if ! aws sts get-caller-identity --profile "$profile" &> /dev/null; then
        log_error "Invalid AWS profile: $profile"
        return 1
    fi
    return 0
}

# Export functions for use in other scripts
export -f log_info log_success log_warning log_error check_aws_cli validate_profile
export AWS_PROFILES DEFAULT_REGION LOG_DIR TIMESTAMP RED GREEN YELLOW NC