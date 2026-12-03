# ================================================================================
# FILE: networking.tf
# ================================================================================
#
# Purpose:
#   Establish a minimal network for the Chrome Remote Desktop lab.
#
# Design:
#   - One VPC with one public subnet for the two desktop hosts and the
#     Packer build instance.
#   - Egress through an Internet Gateway. Chrome Remote Desktop needs only
#     outbound HTTPS: the hosts dial out to Google's relay, so no inbound
#     port is required for it.
#
# Notes:
#   - CIDRs and AZ IDs are examples. Align to your region and IP plan.
#
# ================================================================================


# ================================================================================
# SECTION: VPC
# ================================================================================

# Create VPC for the lab environment.
resource "aws_vpc" "crd_vpc" {
  cidr_block           = "10.0.0.0/24" # /24 for this lab environment
  enable_dns_support   = true          # Required for VPC DNS resolution
  enable_dns_hostnames = true          # Enable EC2 DNS hostnames

  tags = {
    Name = var.vpc_name
  }
}


# ================================================================================
# SECTION: Internet Gateway
# ================================================================================

# Provide internet egress for resources in the public subnet.
resource "aws_internet_gateway" "crd_igw" {
  vpc_id = aws_vpc.crd_vpc.id

  tags = {
    Name = "crd-igw"
  }
}


# ================================================================================
# SECTION: Subnet
# ================================================================================

# Public subnet for the desktop hosts and the Packer build instance.
resource "aws_subnet" "crd_subnet" {
  vpc_id                  = aws_vpc.crd_vpc.id
  cidr_block              = "10.0.0.64/26" # ~62 usable IPs
  map_public_ip_on_launch = true           # Auto-assign public IPv4
  availability_zone_id    = "use1-az6"     # Example AZ (region-specific)

  tags = {
    Name = "crd-subnet"
  }
}


# ================================================================================
# SECTION: Route Table
# ================================================================================

# Public route table: default route to IGW for direct internet access.
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.crd_vpc.id

  tags = {
    Name = "crd-public-route-table"
  }
}

# Public default route to the Internet Gateway.
resource "aws_route" "public_default" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.crd_igw.id
}

# Associate the public subnet with the public route table.
resource "aws_route_table_association" "rt_assoc_public" {
  subnet_id      = aws_subnet.crd_subnet.id
  route_table_id = aws_route_table.public.id
}
