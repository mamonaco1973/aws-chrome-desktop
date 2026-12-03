# ------------------------------------------------------------------------------
# VARIABLE: vpc_name
# ------------------------------------------------------------------------------
# Purpose:
#   - Logical name applied to the VPC resource. apply.sh and 03-servers find
#     the VPC by this Name tag.
# ------------------------------------------------------------------------------
variable "vpc_name" {
  description = "Name for the VPC"
  type        = string
  default     = "crd-vpc"
}
