# ==============================================================================
# EC2 Instance: Windows Server 2025
# ------------------------------------------------------------------------------
# Standalone (workgroup) Windows host, reached over Chrome Remote Desktop
# (RDP through SSM port forwarding). User data creates the local crduser account and installs the CRD
# host and Chrome; register-crd.sh links the host to a Google account.
# ==============================================================================

resource "aws_instance" "windows_instance" {

  ami = data.aws_ami.windows_ami.id

  # t3.large: 2 vCPU, 8 GiB RAM. Server 2025 with a desktop session and
  # Chrome is sluggish on 4 GiB.
  instance_type = "t3.large"

  subnet_id = data.aws_subnet.crd_subnet.id

  # No inbound ports: CRD (curtain mode RDP is local) and SSM are outbound.
  vpc_security_group_ids = [aws_security_group.crd_sg.id]

  associate_public_ip_address = true

  # Secrets Manager (crduser password, CRD PIN) and SSM.
  iam_instance_profile = aws_iam_instance_profile.ec2_secrets_profile.name

  user_data = templatefile("./scripts/userdata.ps1", {
    user_secret = "crduser_credentials_crd"
    region      = var.region
  })

  tags = {
    Name = "crd-windows"
  }
}
