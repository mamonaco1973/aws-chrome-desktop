# ==============================================================================
# Provider Configuration
# ------------------------------------------------------------------------------
# Defines the AWS provider and default region.
# Modify region if deploying outside us-east-1.
# ==============================================================================

provider "aws" {
  region = "us-east-1"
}


# ==============================================================================
# Data Sources: Secrets (created in 01-network)
# ------------------------------------------------------------------------------
# The hosts read these at boot (crduser password) and at registration (PIN).
# ==============================================================================

data "aws_secretsmanager_secret" "user_secret" {
  name = "crduser_credentials_crd"
}

data "aws_secretsmanager_secret" "pin_secret" {
  name = "pin_crd"
}


# ==============================================================================
# Data Source: VPC
# ------------------------------------------------------------------------------
# Locates the lab VPC by its Name tag (var.vpc_name).
# ==============================================================================

data "aws_vpc" "crd_vpc" {
  filter {
    name   = "tag:Name"
    values = [var.vpc_name]
  }
}


# ==============================================================================
# Data Source: Public Subnet
# ==============================================================================

data "aws_subnet" "crd_subnet" {

  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.crd_vpc.id]
  }

  filter {
    name   = "tag:Name"
    values = ["crd-subnet"]
  }
}


# ==============================================================================
# Data Source: Windows Server 2025 AMI
# ------------------------------------------------------------------------------
# Retrieves the most recent Windows Server 2025 AMI from AWS.
# ==============================================================================

data "aws_ami" "windows_ami" {

  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["Windows_Server-2025-English-Full-Base-*"]
  }
}
