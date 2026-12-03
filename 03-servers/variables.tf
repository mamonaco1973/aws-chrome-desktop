# ------------------------------------------------------------------------------
# VARIABLE: vpc_name
# ------------------------------------------------------------------------------
# Purpose:
#   - Name tag of the VPC created in 01-network.
# ------------------------------------------------------------------------------
variable "vpc_name" {
  description = "Name for the VPC"
  type        = string
  default     = "crd-vpc"
}

# ------------------------------------------------------------------------------
# VARIABLE: region
# ------------------------------------------------------------------------------
# Purpose:
#   - Passed to the hosts so their AWS CLI calls name the region explicitly.
# ------------------------------------------------------------------------------
variable "region" {
  description = "AWS region of the lab"
  type        = string
  default     = "us-east-1"
}
