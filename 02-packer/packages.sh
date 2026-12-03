#!/bin/bash
set -euo pipefail

# ==========================================================================================
# Base Package Installation
# ==========================================================================================
# Installs the utilities the other provisioning scripts and the boot-time
# user-data rely on:
#   - unzip      : AWS CLI v2 installer (awscli.sh)
#   - jq         : parsing Secrets Manager JSON at boot
#   - curl / git : downloads
#   - packagekit : referenced by the polkit rule in xrdp.sh
#   - less / nano / vim : basic utilities
# ==========================================================================================

export DEBIAN_FRONTEND=noninteractive

# Snap stays installed: the base AMI's SSM agent is a snap, and the XAUTHORITY
# export in /etc/xrdp/startwm.sh (xrdp.sh) lets snaps open windows under XRDP.
apt-get update -y

apt-get install -y less unzip jq curl git nano vim packagekit
