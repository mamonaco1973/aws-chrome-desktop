# ================================================================================
# FILE: security_groups.tf
# ================================================================================
#
# Purpose:
#   One security group for both desktop hosts, with NO inbound rules.
#
# Design:
#   Everything the lab uses is outbound from the hosts:
#     - Chrome Remote Desktop: the host connects out to Google over HTTPS.
#       On Windows, curtain mode's RDP session stays inside the instance.
#     - SSM (register-crd.sh, Session Manager, port forwarding): the agent
#       connects out to AWS.
#     - Secrets Manager and package downloads.
#   XRDP and RDP still work through SSM port forwarding, and a shell through
#   Session Manager (see README), without opening a port.
#
# ================================================================================

resource "aws_security_group" "crd_sg" {
  name        = "crd-egress-only"
  description = "Chrome Remote Desktop hosts: outbound only, no ingress"
  vpc_id      = data.aws_vpc.crd_vpc.id

  # Allow all outbound traffic (Chrome Remote Desktop, SSM, packages).
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "crd-egress-only"
  }
}
