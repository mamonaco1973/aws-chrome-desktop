#!/bin/bash
set -euo pipefail

rm -f -r /root/userdata.log
LOG="/root/userdata.log"
touch "$LOG"
chmod 600 "$LOG"

exec > >(tee -a "$LOG") 2>&1

echo "================================================================================"
echo "user-data start: $(date -Is)"
echo "================================================================================"

trap 'rc=$?; echo "ERROR: exit=$rc line=$LINENO cmd=$BASH_COMMAND time=$(date -Is)"; exit $rc' ERR

# Xubuntu + Chrome Remote Desktop bootstrap.
# - Creates the local desktop user (crduser) with its password from
#   Secrets Manager and passwordless sudo.
# - Enables SSH password authentication (XRDP already uses PAM).
# - Writes a ready marker that register-crd.sh waits for.
#
# The host is NOT registered with Google here: that needs a one-time code
# from https://remotedesktop.google.com/headless, which register-crd.sh
# sends over SSM once this script has finished.

export DEBIAN_FRONTEND=noninteractive

# Section 1: Read the desktop user's credentials.
secretValue="$(aws secretsmanager get-secret-value --region "${region}" \
  --secret-id "${user_secret}" --query SecretString --output text)"

user_name="$(echo "$secretValue" | jq -r '.username')"
user_password="$(echo "$secretValue" | jq -r '.password')"

# Section 2: Create the user.
# /etc/skel (from the AMI) supplies the desktop icons, screensaver default
# and ~/.chrome-remote-desktop-session (Xfce).
touch /etc/skel/.Xauthority
chmod 600 /etc/skel/.Xauthority

useradd -m -s /bin/bash "$user_name"
echo "$user_name:$user_password" | chpasswd
chmod 700 "/home/$user_name"

# sudo: the desktop user is the lab's admin. Current CRD packages no longer
# create a chrome-remote-desktop group, so no group membership is needed.
usermod -aG sudo "$user_name"

# start-host enables its systemd unit with "sudo -k -- systemctl ...", run
# non-interactively by register-crd.sh, so sudo must not prompt.
echo "$user_name ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/10-crd-user
chmod 440 /etc/sudoers.d/10-crd-user

# Section 3: Enable password authentication for SSH.
sed -i 's/PasswordAuthentication no/PasswordAuthentication yes/g' \
  /etc/ssh/sshd_config.d/60-cloudimg-settings.conf
systemctl restart ssh

# Section 4: Signal readiness to register-crd.sh.
mkdir -p /var/lib/crd
date -Is > /var/lib/crd/ready

echo "================================================================================"
echo "user-data complete: $(date -Is)"
echo "================================================================================"
