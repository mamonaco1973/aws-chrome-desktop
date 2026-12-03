#!/bin/bash
# ==============================================================================
# Chrome Remote Desktop Lab Deployment Script
# ------------------------------------------------------------------------------
# Automates a three-phase build, then registration:
#   1. Deploy the VPC and the lab's secrets with Terraform.
#   2. Build a Xubuntu + XRDP + Chrome Remote Desktop AMI with Packer.
#   3. Deploy the Xubuntu and Windows Server 2025 hosts.
#   4. Run ./register-crd.sh (interactive terminals only), which waits for
#      each host and asks for its one-time code from
#      https://remotedesktop.google.com/headless.
#
# Requirements:
#   - AWS CLI configured.
#   - Terraform and Packer installed.
#   - ./check_env.sh available for pre-check validation.
#   - ./validate.sh available for post-build verification.
#
# Exit Codes:
#   - 0 : Success.
#   - 1 : Failed pre-check or missing directories.
# ==============================================================================

# ------------------------------------------------------------------------------
# Configuration
# ------------------------------------------------------------------------------
export AWS_DEFAULT_REGION="us-east-1"
set -e


# ------------------------------------------------------------------------------
# Environment Pre-Check
# ------------------------------------------------------------------------------
# Validate tooling and local prerequisites before starting.
# ------------------------------------------------------------------------------
echo "NOTE: Running environment validation..."
./check_env.sh
if [ $? -ne 0 ]; then
  echo "ERROR: Environment check failed. Exiting."
  exit 1
fi


# ------------------------------------------------------------------------------
# Phase 1: Build Network and Secrets
# ------------------------------------------------------------------------------
# The VPC hosts the Packer build; the secrets must exist before the hosts.
# ------------------------------------------------------------------------------
echo "NOTE: Building network and secrets..."

cd 01-network || { echo "ERROR: Missing 01-network dir"; exit 1; }

terraform init
terraform apply -auto-approve

cd .. || exit


# ------------------------------------------------------------------------------
# Phase 2: Build Chrome Desktop AMI with Packer
# ------------------------------------------------------------------------------
# Resolve network values from the target VPC/subnet, then build the AMI.
# ------------------------------------------------------------------------------
vpc_id=$(aws ec2 describe-vpcs \
  --filters "Name=tag:Name,Values=crd-vpc" \
  --query "Vpcs[0].VpcId" \
  --output text)

subnet_id=$(aws ec2 describe-subnets \
  --filters \
    "Name=vpc-id,Values=${vpc_id}" \
    "Name=tag:Name,Values=crd-subnet" \
  --query "Subnets[0].SubnetId" \
  --output text)

cd 02-packer || { echo "ERROR: Missing 02-packer dir"; exit 1; }

echo "NOTE: Building Chrome Desktop AMI with Packer..."

packer init ./chrome_desktop_ami.pkr.hcl
packer build -var "vpc_id=${vpc_id}" -var "subnet_id=${subnet_id}" \
  ./chrome_desktop_ami.pkr.hcl || {
    echo "ERROR: Packer build failed. Aborting."
    cd ..
    exit 1
  }

cd .. || exit


# ------------------------------------------------------------------------------
# Phase 3: Build EC2 Server Instances
# ------------------------------------------------------------------------------
# Deploy servers after AMI build completes.
# ------------------------------------------------------------------------------
echo "NOTE: Building EC2 server instances..."

cd 03-servers || { echo "ERROR: Missing 03-servers dir"; exit 1; }

terraform init
terraform apply -auto-approve

cd .. || exit


# ------------------------------------------------------------------------------
# Chrome Remote Desktop Registration
# ------------------------------------------------------------------------------
# Needs a person at the keyboard to paste two codes, so it only runs from an
# interactive terminal. Otherwise run ./register-crd.sh yourself.
# ------------------------------------------------------------------------------
if [ -t 0 ]; then
  ./register-crd.sh
else
  echo "NOTE: Not an interactive terminal; run ./register-crd.sh to link the hosts."
fi


# ------------------------------------------------------------------------------
# Build Validation
# ------------------------------------------------------------------------------
# Run post-build validation checks.
# ------------------------------------------------------------------------------
./validate.sh
