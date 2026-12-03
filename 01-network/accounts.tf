# ================================================================================
# FILE: accounts.tf
# ================================================================================
#
# Purpose:
#   Generate the lab's credentials and store them in AWS Secrets Manager:
#     - crduser's password, the same on the Windows and Xubuntu hosts.
#     - The Chrome Remote Desktop PIN shared by both hosts.
#
# Design:
#   - The password is memorable: <word>-<6 digits> (e.g. orange-481920).
#   - The PIN is 6 digits: Chrome Remote Desktop accepts digits only, 6 or
#     more of them.
#   - No credentials exposed via Terraform outputs; validate.sh reads them.
#   - recovery_window_in_days = 0 so destroy deletes the secrets at once and
#     a rebuild can reuse the names.
#
# ================================================================================


# ================================================================================
# SECTION: Memorable Word Source List
# ================================================================================

locals {
  memorable_words = [
    "bright",
    "simple",
    "orange",
    "window",
    "little",
    "people",
    "friend",
    "yellow",
    "animal",
    "family",
    "circle",
    "moment",
    "summer",
    "button",
    "planet",
    "rocket",
    "silver",
    "forest",
    "stream",
    "butter",
    "castle",
    "wonder",
    "gentle",
    "driver",
    "coffee"
  ]
}


# ================================================================================
# SECTION: crduser Credential (shared by both hosts)
# ================================================================================

# Select one random memorable word.
resource "random_shuffle" "word" {
  input        = local.memorable_words
  result_count = 1
}

# Generate one random 6-digit number.
resource "random_integer" "num" {
  min = 100000
  max = 999999
}

resource "aws_secretsmanager_secret" "user_secret" {
  name                    = "crduser_credentials_crd"
  description             = "crduser credentials on both lab hosts"
  recovery_window_in_days = 0
}

# Password format: <word>-<number>.
resource "aws_secretsmanager_secret_version" "user_secret_version" {
  secret_id = aws_secretsmanager_secret.user_secret.id

  secret_string = jsonencode({
    username = "crduser"
    password = format("%s-%d", random_shuffle.word.result[0], random_integer.num.result)
  })
}


# ================================================================================
# SECTION: Chrome Remote Desktop PIN
# ================================================================================

resource "random_integer" "pin" {
  min = 100000
  max = 999999
}

resource "aws_secretsmanager_secret" "pin_secret" {
  name                    = "pin_crd"
  description             = "Chrome Remote Desktop PIN for both hosts"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "pin_secret_version" {
  secret_id = aws_secretsmanager_secret.pin_secret.id

  secret_string = jsonencode({
    pin = tostring(random_integer.pin.result)
  })
}
