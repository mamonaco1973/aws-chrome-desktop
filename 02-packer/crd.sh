#!/bin/bash
set -euo pipefail

# ================================================================================
# Chrome Remote Desktop Host Installation Script
# ================================================================================
# Description:
#   Installs the Chrome Remote Desktop host from Google's .deb and makes Xfce
#   the session it starts for every new user.
#
# Notes:
#   - Registering the host with a Google account is NOT done here: it needs a
#     one-time code from https://remotedesktop.google.com/headless, which
#     register-crd.sh sends to the running instance over SSM.
#   - The .deb adds Google's chrome-remote-desktop APT repository, so the host
#     updates with apt like everything else.
#   - The package's dependencies (xvfb, xserver-xorg-video-dummy, xbase-clients,
#     python3-xdg, ...) all resolve on Ubuntu 26.04.
# ================================================================================

export DEBIAN_FRONTEND=noninteractive

# ================================================================================
# Step 1: Download and install the host package
# ================================================================================
echo "NOTE: Installing Chrome Remote Desktop host..."
cd /tmp
curl -sSL -o chrome-remote-desktop.deb \
  https://dl.google.com/linux/direct/chrome-remote-desktop_current_amd64.deb
apt-get install -y ./chrome-remote-desktop.deb
rm -f chrome-remote-desktop.deb

# ================================================================================
# Step 2: Start Xfce in Chrome Remote Desktop sessions (new users)
# ================================================================================
# The host runs ~/.chrome-remote-desktop-session in its own virtual display.
# Xsession loads the same environment a normal X login gets.
cat >/etc/skel/.chrome-remote-desktop-session <<'EOF'
exec /etc/X11/Xsession /usr/bin/xfce4-session
EOF

echo "NOTE: Chrome Remote Desktop host installed."
dpkg -s chrome-remote-desktop | grep '^Version'
