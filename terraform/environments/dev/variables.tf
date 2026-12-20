variable "aws_region" {
  description = "AWS deployment region."
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Project identifier."
  type        = string
  default     = "zenvik-platform-dev"
}

variable "vpc_cidr" {
  description = "VPC CIDR range."
  type        = string
  default     = "10.20.0.0/16"
}

variable "availability_zones" {
  description = "Two Availability Zones."
  type        = list(string)
  default     = ["ap-south-1a", "ap-south-1b"]
}

variable "public_subnet_cidrs" {
  type    = list(string)
  default = ["10.20.1.0/24", "10.20.2.0/24"]
}

variable "private_subnet_cidrs" {
  type    = list(string)
  default = ["10.20.11.0/24", "10.20.12.0/24"]
}

variable "tags" {
  description = "Common resource tags."
  type        = map(string)

  default = {
    Project     = "ZENVIK"
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}

################################################################################
# VPC endpoints
################################################################################

variable "vpc_interface_endpoints" {
  description = "Interface endpoints required by private EKS nodes without NAT. Each costs roughly USD 0.01/hour per AZ plus data processing."
  type        = list(string)
  default     = ["ec2", "ecr.api", "ecr.dkr", "sts"]
}

variable "vpc_endpoint_az_count" {
  description = "Number of private subnets (AZs) to place interface endpoint ENIs in. 1 halves endpoint cost (dev); use 2 for AZ resilience (prod)."
  type        = number
  default     = 1

  validation {
    condition     = var.vpc_endpoint_az_count >= 1 && var.vpc_endpoint_az_count <= 2
    error_message = "vpc_endpoint_az_count must be 1 or 2."
  }
}

################################################################################
# EKS
################################################################################

variable "eks_cluster_name" {
  description = "EKS cluster name. Defaults to project_name."
  type        = string
  default     = null
}

variable "eks_kubernetes_version" {
  description = "EKS Kubernetes version. Verify it is in standard support: aws eks describe-cluster-versions --region ap-south-1"
  type        = string
  default     = "1.35"
}

variable "eks_endpoint_private_access_cidrs" {
  description = "CIDRs (bastion/VPN/CI inside or connected to the VPC) allowed to reach the private Kubernetes API on 443."
  type        = list(string)
  default     = []
}

variable "eks_cluster_admin_principal_arns" {
  description = "Additional IAM principal ARNs granted cluster-admin through EKS access entries."
  type        = list(string)
  default     = []
}

variable "eks_enabled_cluster_log_types" {
  description = "Control plane log types to ship to CloudWatch."
  type        = list(string)
  default     = ["audit", "authenticator"]
}

variable "eks_cluster_log_retention_days" {
  description = "CloudWatch retention for control plane logs."
  type        = number
  default     = 7
}

variable "eks_node_groups" {
  description = "Managed node groups (see modules/eks variable node_groups)."
  type        = any
  default = {
    general = {
      instance_types = ["t3.medium"]
      capacity_type  = "ON_DEMAND"
      min_size       = 1
      max_size       = 3
      desired_size   = 2
      disk_size      = 30
      labels = {
        role = "general"
      }
    }
  }
}
