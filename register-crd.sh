#!/bin/bash
# ==============================================================================
# register-crd.sh - Link the lab hosts to your Google account
# ------------------------------------------------------------------------------
# Chrome Remote Desktop registers a host with a one-time authorization code
# from https://remotedesktop.google.com/headless. The code:
#   - works for ONE host, so each host needs its own,
#   - expires within minutes, so it can't be supplied before the build,
#   - needs an interactive Google sign-in, so it can't be scripted.
#
# For each host this script:
#   1. waits until the host is online in SSM and its user data has finished,
#   2. asks you to paste a code (or the whole command the page shows),
#   3. runs the host's registration command over SSM Run Command with the
#      PIN from Secrets Manager (pin_crd).
#
# Nothing logs into the hosts: you open the page in YOUR browser, and the
# code reaches the host through SSM.
#
# Usage:
#   ./register-crd.sh            # both hosts (Xubuntu, then Windows)
#   ./register-crd.sh linux      # just the Xubuntu host
#   ./register-crd.sh windows    # just the Windows host
#
# Re-running registers the host again; the old entry shows as offline in
# your device list until you delete it.
# ==============================================================================

set -euo pipefail

export AWS_DEFAULT_REGION="us-east-1"

HEADLESS_URL="https://remotedesktop.google.com/headless"
REDIRECT_URL="https://remotedesktop.google.com/_/oauthredirect"
CRD_USER="crduser"

# Names shown in your Chrome Remote Desktop device list.
LINUX_CRD_NAME="AWS - Xubuntu 26.04"
WINDOWS_CRD_NAME="AWS - Windows 2025"


# ------------------------------------------------------------------------------
# Registration commands (run on the host by SSM)
# ------------------------------------------------------------------------------
# __CODE__ and __REGION__ are substituted before sending. The code is
# validated to [A-Za-z0-9/_.-] first, so it can't break out of the quoting.
# ------------------------------------------------------------------------------

# Runs as root under AWS-RunShellScript. start-host refuses to configure a
# host for root, so it runs as the desktop user; it then enables the
# chrome-remote-desktop@<user> unit through passwordless sudo.
read -r -d '' LINUX_REGISTER <<EOF || true
set -e
pin=\$(aws secretsmanager get-secret-value --region __REGION__ --secret-id pin_crd \\
  --query SecretString --output text | jq -r .pin)
runuser -l ${CRD_USER} -c "DISPLAY= /opt/google/chrome-remote-desktop/start-host \\
  --code='__CODE__' --redirect-url='${REDIRECT_URL}' --name='${LINUX_CRD_NAME}' --pin='\$pin'"
systemctl is-active chrome-remote-desktop@${CRD_USER}
EOF

# Runs as SYSTEM under AWS-RunPowerShellScript. The host binary has lived
# under both Program Files folders across releases, so search both.
read -r -d '' WINDOWS_REGISTER <<'EOF' || true
$ErrorActionPreference = 'Stop'
$env:Path += ';C:\Program Files\Amazon\AWSCLIV2'
$pin = (aws secretsmanager get-secret-value --region __REGION__ --secret-id pin_crd `
  --query SecretString --output text | ConvertFrom-Json).pin
$roots = @("$env:ProgramFiles\Google\Chrome Remote Desktop",
           "${env:ProgramFiles(x86)}\Google\Chrome Remote Desktop")
$exe = Get-ChildItem -Path $roots -Recurse -Filter remoting_start_host.exe `
  -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $exe) { throw 'remoting_start_host.exe not found' }
& $exe.FullName --code="__CODE__" --redirect-url="__REDIRECT__" `
  --name="__NAME__" --pin="$pin"
if ($LASTEXITCODE -ne 0) { throw "remoting_start_host.exe exited $LASTEXITCODE" }
Get-Service chromoting -ErrorAction SilentlyContinue | Format-Table -AutoSize Name, Status
EOF

LINUX_READY='test -f /var/lib/crd/ready && echo READY || echo WAITING'
WINDOWS_READY="if (Test-Path 'C:\\ProgramData\\crd\\ready.txt') { 'READY' } else { 'WAITING' }"


# ------------------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------------------

instance_id_by_name() {
  aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=$1" "Name=instance-state-name,Values=running" \
    --query "Reservations[].Instances[].InstanceId" --output text | xargs
}

# ssm_run <instance-id> <document> <script> [timeout-seconds]
# Prints the command's output; returns 0 only if it succeeded.
ssm_run() {
  local id="$1" doc="$2" script="$3" timeout="${4:-300}"
  local params cid status="Pending" waited=0

  params="$(jq -n --arg s "$script" '{commands: ($s | split("\n"))}')"
  cid="$(aws ssm send-command --instance-ids "$id" --document-name "$doc" \
    --parameters "$params" --query Command.CommandId --output text)"

  while [ "$waited" -lt "$timeout" ]; do
    sleep 3
    waited=$((waited + 3))
    status="$(aws ssm get-command-invocation --command-id "$cid" \
      --instance-id "$id" --query Status --output text 2>/dev/null || echo Pending)"
    case "$status" in
      Pending|InProgress|Delayed) continue ;;
      *) break ;;
    esac
  done

  aws ssm get-command-invocation --command-id "$cid" --instance-id "$id" \
    --query StandardOutputContent --output text 2>/dev/null || true
  if [ "$status" != "Success" ]; then
    aws ssm get-command-invocation --command-id "$cid" --instance-id "$id" \
      --query StandardErrorContent --output text 2>/dev/null >&2 || true
    return 1
  fi
}

# wait_ready <label> <instance-id> <document> <ready-check>
# Waits for the SSM agent, then for the user data's ready marker.
wait_ready() {
  local label="$1" id="$2" doc="$3" check="$4" ping out i

  printf "NOTE: Waiting for %s to come online in SSM" "$label"
  for i in $(seq 1 90); do
    ping="$(aws ssm describe-instance-information \
      --filters "Key=InstanceIds,Values=$id" \
      --query "InstanceInformationList[0].PingStatus" --output text 2>/dev/null || true)"
    [ "$ping" = "Online" ] && break
    printf "."
    sleep 20
  done
  echo
  [ "$ping" = "Online" ] || { echo "ERROR: $label never came online in SSM."; return 1; }

  printf "NOTE: Waiting for %s to finish its user data" "$label"
  for i in $(seq 1 90); do
    out="$(ssm_run "$id" "$doc" "$check" 120 2>/dev/null || true)"
    if [[ "$out" == *READY* ]]; then
      echo
      return 0
    fi
    printf "."
    sleep 20
  done
  echo
  echo "ERROR: $label user data did not finish within 30 minutes."
  return 1
}

# Accepts a bare code or any of the commands the headless page shows
# (Debian, Windows, Mac), and prints just the code.
extract_code() {
  local line="$1"
  if [[ "$line" =~ --code=\"?([^\"[:space:]]+) ]]; then
    line="${BASH_REMATCH[1]}"
  fi
  line="${line//[[:space:]]/}"
  if [[ "$line" =~ ^[A-Za-z0-9/_.-]{10,}$ ]]; then
    printf "%s" "$line"
  fi
}

# register <label> <name-tag> <document> <ready-check> <script-template> <crd-name>
register() {
  local label="$1" name="$2" doc="$3" check="$4" template="$5" crd_name="$6"
  local id line code script

  id="$(instance_id_by_name "$name")"
  if [ -z "$id" ]; then
    echo "ERROR: No running instance tagged Name=$name. Run ./apply.sh first."
    return 1
  fi

  echo
  echo "============================================================"
  echo "$label ($name, $id)"
  echo "============================================================"

  wait_ready "$label" "$id" "$doc" "$check"

  while true; do
    echo
    echo "In your browser, open: $HEADLESS_URL"
    echo "Sign in, click Begin > Next > Authorize, and copy the command shown"
    echo "(any OS tab) or just the code. It expires in a few minutes."
    read -r -p "Paste for $label (Enter to skip): " line
    if [ -z "$line" ]; then
      echo "NOTE: Skipped $label. Run ./register-crd.sh $( [ "$doc" = AWS-RunShellScript ] && echo linux || echo windows ) later."
      return 0
    fi

    code="$(extract_code "$line")"
    if [ -z "$code" ]; then
      echo "ERROR: That doesn't look like a code or a start-host command. Try again."
      continue
    fi

    script="${template//__CODE__/$code}"
    script="${script//__REGION__/$AWS_DEFAULT_REGION}"
    script="${script//__REDIRECT__/$REDIRECT_URL}"
    script="${script//__NAME__/$crd_name}"

    echo "NOTE: Registering $label..."
    if ssm_run "$id" "$doc" "$script" 180; then
      echo "NOTE: $label registered. It appears as '$crd_name' at"
      echo "      https://remotedesktop.google.com/access"
      return 0
    fi
    echo "ERROR: Registration failed (output above). An expired or reused code"
    echo "       is the usual cause: get a fresh one and paste it."
  done
}


# ------------------------------------------------------------------------------
# Main
# ------------------------------------------------------------------------------

target="${1:-all}"

case "$target" in
  linux|windows|all) ;;
  *) echo "Usage: $0 [linux|windows|all]"; exit 1 ;;
esac

if [ "$target" = "linux" ] || [ "$target" = "all" ]; then
  register "Xubuntu desktop" "crd-xubuntu" "AWS-RunShellScript" \
    "$LINUX_READY" "$LINUX_REGISTER" "$LINUX_CRD_NAME"
fi

if [ "$target" = "windows" ] || [ "$target" = "all" ]; then
  register "Windows Server 2025" "crd-windows" "AWS-RunPowerShellScript" \
    "$WINDOWS_READY" "$WINDOWS_REGISTER" "$WINDOWS_CRD_NAME"
fi

echo
echo "NOTE: Connect at https://remotedesktop.google.com/access with the PIN"
echo "      from ./validate.sh."
