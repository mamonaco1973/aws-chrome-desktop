# ==============================================================================
# Packer Build: Xubuntu AMI on Ubuntu 26.04 (Resolute)
# ------------------------------------------------------------------------------
# Purpose:
#   - Build a custom AMI for Xubuntu + XRDP + Chrome Remote Desktop.
#   - Start from Canonical Ubuntu 26.04 (Resolute) AMI.
#   - Install only what a CRD demo needs: Xfce, XRDP, Chrome, the CRD
#     host, and the AWS CLI (user data reads Secrets Manager with it).
#   - Output a timestamped AMI for Terraform or EC2 launches.
#
# Notes:
#   - Requires outbound internet during provisioning.
#   - vpc_id/subnet_id may be empty to use default network.
# ==============================================================================

# ------------------------------------------------------------------------------
# Packer Plugin Configuration
# ------------------------------------------------------------------------------
# Defines the Amazon plugin used to interact with AWS services.
# ------------------------------------------------------------------------------
packer {
  required_plugins {
    amazon = {
      source  = "github.com/hashicorp/amazon" # Official HashiCorp plugin.
      version = "~> 1"                        # Compatible versions in v1.
    }
  }
}

# ------------------------------------------------------------------------------
# Data Source: Base Ubuntu 26.04 AMI
# ------------------------------------------------------------------------------
# Fetches the most recent Canonical-owned Ubuntu 26.04 (Resolute) AMI.
# ------------------------------------------------------------------------------
data "amazon-ami" "ubuntu_2604" {
  filters = {
    name                = "ubuntu/images/hvm-ssd-gp3/ubuntu-resolute-26.04-amd64-server-*"
    virtualization-type = "hvm"
    root-device-type    = "ebs"
  }

  most_recent = true
  owners      = ["099720109477"] # Canonical AWS account ID.
}

# ------------------------------------------------------------------------------
# Variables: Build-Time Inputs
# ------------------------------------------------------------------------------
# Controls region, instance type, and optional VPC/subnet placement.
# ------------------------------------------------------------------------------
variable "region" {
  default = "us-east-1" # Default AWS region.
}

variable "instance_type" {
  default = "m5.large" # The trimmed image needs no large build instance.
}

variable "vpc_id" {
  description = "The ID of the VPC to use."
  default     = ""
}

variable "subnet_id" {
  description = "The ID of the subnet to use."
  default     = ""
}

# ------------------------------------------------------------------------------
# Amazon-EBS Source Block
# ------------------------------------------------------------------------------
# Launches a temporary instance from the base AMI and creates a reusable AMI.
# ------------------------------------------------------------------------------
source "amazon-ebs" "chrome_desktop_ami" {
  region        = var.region
  instance_type = var.instance_type
  source_ami    = data.amazon-ami.ubuntu_2604.id
  ssh_username  = "ubuntu"
  ami_name      = "chrome_desktop_ami_${replace(timestamp(), ":", "-")}"
  ssh_interface = "public_ip"
  vpc_id        = var.vpc_id
  subnet_id     = var.subnet_id

  # ---------------------------------------------------------------------------
  # Root EBS Volume Configuration
  # ---------------------------------------------------------------------------
  launch_block_device_mappings {
    device_name           = "/dev/sda1"
    volume_size           = "32"
    volume_type           = "gp3"
    delete_on_termination = "true"
  }

  tags = {
    Name = "chrome_desktop_ami_${replace(timestamp(), ":", "-")}"
  }
}

# ------------------------------------------------------------------------------
# Build Block: Provisioning Scripts
# ------------------------------------------------------------------------------
# Runs scripts in order to install the desktop, remote access, and Chrome.
# ------------------------------------------------------------------------------
build {
  sources = ["source.amazon-ebs.chrome_desktop_ami"]

  # Install base packages and dependencies.
  provisioner "shell" {
    script          = "./packages.sh"
    execute_command = "sudo -E bash '{{.Path}}'"
  }

  # Install Xubuntu desktop.
  provisioner "shell" {
    script          = "./xubuntu.sh"
    execute_command = "sudo -E bash '{{.Path}}'"
  }

  # Install XRDP (RDP server).
  provisioner "shell" {
    script          = "./xrdp.sh"
    execute_command = "sudo -E bash '{{.Path}}'"
  }

  # Install Google Chrome.
  provisioner "shell" {
    script          = "./chrome.sh"
    execute_command = "sudo -E bash '{{.Path}}'"
  }

  # Install the Chrome Remote Desktop host (registered at runtime).
  provisioner "shell" {
    script          = "./crd.sh"
    execute_command = "sudo -E bash '{{.Path}}'"
  }

  # Install AWS CLI.
  provisioner "shell" {
    script          = "./awscli.sh"
    execute_command = "sudo -E bash '{{.Path}}'"
  }

  # Install desktop icons / shortcuts.
  provisioner "shell" {
    script          = "./desktop.sh"
    execute_command = "sudo -E bash '{{.Path}}'"
  }
}
