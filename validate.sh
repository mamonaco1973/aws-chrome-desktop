#!/bin/bash
# ================================================================================
# FILE: validate.sh
# ================================================================================
#
# Purpose:
#   Print the two hosts, crduser's password (the same on both), and the
#   Chrome Remote Desktop PIN for quick copy/paste.
#
# Requirements:
#   - AWS CLI and jq.
#   - Instances tagged Name = crd-windows and Name = crd-xubuntu.
#
# ================================================================================

set -euo pipefail

export AWS_DEFAULT_REGION="us-east-1"

# ================================================================================
# SECTION: Helpers
# ================================================================================

get_public_dns_by_name_tag() {
  aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=$1" "Name=instance-state-name,Values=running" \
    --query "Reservations[].Instances[].PublicDnsName" \
    --output text | xargs
}

# get_secret_field <secret-id> <field>
get_secret_field() {
  aws secretsmanager get-secret-value --secret-id "$1" \
    --query SecretString --output text 2>/dev/null | jq -r ".$2" || true
}

print_kv() {
  printf "%-22s %s\n" "$1:" "$2"
}

or_missing() {
  if [ -z "$1" ]; then echo "NOT FOUND ($2)"; else echo "$1"; fi
}

# ================================================================================
# SECTION: Lookups
# ================================================================================

windows_dns="$(get_public_dns_by_name_tag crd-windows)"
xubuntu_dns="$(get_public_dns_by_name_tag crd-xubuntu)"
password="$(get_secret_field crduser_credentials_crd password)"
pin="$(get_secret_field pin_crd pin)"

# ================================================================================
# SECTION: Output
# ================================================================================

echo "============================================================"
echo "BUILD VALIDATION RESULTS"
echo "============================================================"
echo
print_kv "Chrome Remote Desktop" "https://remotedesktop.google.com/access"
print_kv "PIN (both hosts)" "$(or_missing "$pin" "secret pin_crd")"
print_kv "Sign-in (both hosts)" "crduser / $(or_missing "$password" "secret crduser_credentials_crd")"
echo
print_kv "Windows host" "$(or_missing "$windows_dns" "Name=crd-windows")"
print_kv "Xubuntu host" "$(or_missing "$xubuntu_dns" "Name=crd-xubuntu")"
echo
echo "Not registered yet? ./register-crd.sh"
echo "============================================================"
