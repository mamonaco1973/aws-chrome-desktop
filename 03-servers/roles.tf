# ================================================================================
# IAM: EC2 Secrets Manager + SSM Access
# ================================================================================
# Purpose:
#   - Creates an EC2 role that can:
#       - Read the lab's two secrets (crduser's password and the CRD PIN).
#       - Register as an SSM managed instance. register-crd.sh sends the
#         Chrome Remote Desktop code to the hosts through SSM Run Command.
#   - Creates an instance profile to attach the role to EC2 instances.
#
# Notes:
#   - Role/profile names include an auto-generated suffix to avoid collisions
#     across repeated deployments.
# ================================================================================

resource "random_id" "iam_suffix" {
  byte_length = 3
}

locals {
  iam_id = "crd-${random_id.iam_suffix.hex}"
}

# ================================================================================
# RESOURCE: aws_iam_role.ec2_secrets_role
# ================================================================================

resource "aws_iam_role" "ec2_secrets_role" {
  name = "tf-role-${local.iam_id}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
}

# ================================================================================
# RESOURCE: aws_iam_policy.secrets_policy
# ================================================================================

resource "aws_iam_policy" "secrets_policy" {
  name        = "tf-secrets-read-${local.iam_id}"
  description = "Allow EC2 to read the Chrome Remote Desktop lab secrets"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "secretsmanager:GetSecretValue",
        "secretsmanager:DescribeSecret"
      ]
      Resource = [
        data.aws_secretsmanager_secret.user_secret.arn,
        data.aws_secretsmanager_secret.pin_secret.arn
      ]
    }]
  })
}

# ================================================================================
# ATTACHMENTS
# ================================================================================

resource "aws_iam_role_policy_attachment" "attach_ssm_policy" {
  role       = aws_iam_role.ec2_secrets_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy_attachment" "attach_secrets_policy" {
  role       = aws_iam_role.ec2_secrets_role.name
  policy_arn = aws_iam_policy.secrets_policy.arn
}

# ================================================================================
# RESOURCE: aws_iam_instance_profile.ec2_secrets_profile
# ================================================================================

resource "aws_iam_instance_profile" "ec2_secrets_profile" {
  name = "tf-profile-${local.iam_id}"
  role = aws_iam_role.ec2_secrets_role.name
}
