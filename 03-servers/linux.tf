# ==============================================================================
# Data Source: Latest Chrome Desktop AMI
# ------------------------------------------------------------------------------
# Retrieves the most recent Xubuntu + XRDP + CRD AMI built by 02-packer.
# ==============================================================================

data "aws_ami" "latest_desktop_ami" {

  most_recent = true

  filter {
    name   = "name"
    values = ["chrome_desktop_ami*"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }

  owners = ["self"]
}


# ==============================================================================
# EC2 Instance: Xubuntu Desktop
# ------------------------------------------------------------------------------
# Ubuntu 26.04 + Xfce, reached over Chrome Remote Desktop (XRDP through SSM
# port forwarding, a shell through Session Manager).
# User data creates the local crduser account; register-crd.sh links the
# host to a Google account afterwards.
# ==============================================================================

resource "aws_instance" "xubuntu_instance" {

  ami           = data.aws_ami.latest_desktop_ami.id
  instance_type = "t3.large"

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 32
    delete_on_termination = true
  }

  subnet_id = data.aws_subnet.crd_subnet.id

  # No inbound ports: CRD and SSM are outbound-only.
  vpc_security_group_ids = [aws_security_group.crd_sg.id]

  associate_public_ip_address = true

  # Secrets Manager (crduser password, CRD PIN) and SSM.
  iam_instance_profile = aws_iam_instance_profile.ec2_secrets_profile.name

  user_data = templatefile("./scripts/userdata.sh", {
    user_secret = "crduser_credentials_crd"
    region      = var.region
  })

  tags = {
    Name = "crd-xubuntu"
  }
}
