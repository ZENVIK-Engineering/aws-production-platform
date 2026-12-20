variable "name" {
  description = "Name prefix for endpoint resources."
  type        = string
}

variable "vpc_id" {
  description = "ID of the VPC the endpoints are created in."
  type        = string
}

variable "interface_endpoints" {
  description = <<-EOT
    AWS service short names to create Interface endpoints for, e.g. "ec2",
    "ecr.api", "ecr.dkr", "sts". Each endpoint is billed per AZ per hour.
  EOT
  type        = list(string)
  default     = []
}

variable "interface_endpoint_subnet_ids" {
  description = "Subnets for interface endpoint ENIs (one ENI per subnet, one subnet per AZ). Fewer subnets lower the cost but reduce AZ resilience."
  type        = list(string)
  default     = []

  validation {
    condition     = length(var.interface_endpoint_subnet_ids) == length(distinct(var.interface_endpoint_subnet_ids))
    error_message = "interface_endpoint_subnet_ids must not contain duplicates."
  }
}

variable "allowed_cidr_blocks" {
  description = "CIDR blocks allowed to reach interface endpoints over HTTPS (typically the VPC CIDR)."
  type        = list(string)
  default     = []
}

variable "enable_s3_gateway_endpoint" {
  description = "Create the (free) S3 Gateway endpoint. Required for ECR image pulls without a NAT Gateway."
  type        = bool
  default     = true
}

variable "gateway_route_table_ids" {
  description = "Route tables to associate with the S3 Gateway endpoint."
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Common resource tags."
  type        = map(string)
  default     = {}
}
