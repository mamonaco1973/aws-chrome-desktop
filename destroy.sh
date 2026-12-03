#!/bin/bash
# ==============================================================================
# Chrome Remote Desktop Lab Teardown Script
# ------------------------------------------------------------------------------
# Performs controlled teardown of deployed AWS resources:
#   1. Destroy the EC2 hosts (Terraform).
#   2. Deregister Packer-built AMIs and delete snapshots.
#   3. Destroy the VPC and secrets (Terraform). The secrets have no recovery
#      window, so a rebuild can reuse their names at once.
#
# NOTE:
#   - The hosts stay listed (offline) in your Chrome Remote Desktop device
#     list. Delete them at https://remotedesktop.google.com/access.
#
# Exit Codes:
#   - 0 : Success.
#   - 1 : Missing dirs or Terraform/AWS CLI failure.
# ==============================================================================

# ------------------------------------------------------------------------------
# Configuration
# ------------------------------------------------------------------------------
export AWS_DEFAULT_REGION="us-east-1"
set -e


# ------------------------------------------------------------------------------
# Phase 1: Destroy EC2 Hosts
# ------------------------------------------------------------------------------
echo "NOTE: Destroying EC2 hosts..."

cd 03-servers || { echo "ERROR: Missing 03-servers dir"; exit 1; }

terraform init
terraform destroy -auto-approve

cd .. || exit


# ------------------------------------------------------------------------------
# Phase 2: Deregister AMIs and Delete Snapshots
# ------------------------------------------------------------------------------
# Removes AMIs matching chrome_desktop_ami* and deletes their snapshots.
# ------------------------------------------------------------------------------
echo "NOTE: Deregistering project AMIs and deleting snapshots..."

for ami_id in $(aws ec2 describe-images \
    --owners self \
    --filters "Name=name,Values=chrome_desktop_ami*" \
    --query "Images[].ImageId" \
    --output text); do

  snapshot_ids=$(aws ec2 describe-images \
      --image-ids "$ami_id" \
      --query "Images[].BlockDeviceMappings[].Ebs.SnapshotId" \
      --output text)

  echo "NOTE: Deregistering AMI: $ami_id"
  aws ec2 deregister-image --image-id "$ami_id"

  for snapshot_id in $snapshot_ids; do
    echo "NOTE: Deleting snapshot: $snapshot_id"
    aws ec2 delete-snapshot --snapshot-id "$snapshot_id"
  done
done


# ------------------------------------------------------------------------------
# Phase 3: Destroy Network and Secrets
# ------------------------------------------------------------------------------
echo "NOTE: Destroying network and secrets..."

cd 01-network || { echo "ERROR: Missing 01-network dir"; exit 1; }

terraform init
terraform destroy -auto-approve

cd .. || exit


# ------------------------------------------------------------------------------
# Completion
# ------------------------------------------------------------------------------
echo "NOTE: Infrastructure teardown complete."
echo "NOTE: Remove the offline 'AWS - Xubuntu 26.04' and 'AWS - Windows 2025'"
echo "      entries at https://remotedesktop.google.com/access"

# ==============================================================================
# End of Script
# ==============================================================================
