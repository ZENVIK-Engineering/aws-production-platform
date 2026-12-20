terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = var.tags
  }
}

module "vpc" {
  source = "../../modules/vpc"

  project_name         = var.project_name
  vpc_cidr             = var.vpc_cidr
  availability_zones   = var.availability_zones
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
  tags                 = var.tags
}

################################################################################
# VPC endpoints — the private subnets have no NAT Gateway, so EKS nodes reach
# AWS APIs (EC2, ECR, STS) and S3 only through these endpoints.
################################################################################

locals {
  eks_cluster_name = coalesce(var.eks_cluster_name, var.project_name)
}

module "vpc_endpoints" {
  source = "../../modules/vpc-endpoints"

  name                          = var.project_name
  vpc_id                        = module.vpc.vpc_id
  interface_endpoints           = var.vpc_interface_endpoints
  interface_endpoint_subnet_ids = slice(module.vpc.private_subnet_ids, 0, var.vpc_endpoint_az_count)
  allowed_cidr_blocks           = [module.vpc.vpc_cidr_block]
  enable_s3_gateway_endpoint    = true
  gateway_route_table_ids       = [module.vpc.private_route_table_id]
  tags                          = var.tags
}

################################################################################
# EKS
################################################################################

module "eks" {
  source = "../../modules/eks"

  cluster_name       = local.eks_cluster_name
  kubernetes_version = var.eks_kubernetes_version
  support_type       = "STANDARD"

  vpc_id                   = module.vpc.vpc_id
  control_plane_subnet_ids = module.vpc.private_subnet_ids
  node_subnet_ids          = module.vpc.private_subnet_ids

  # Private-only API endpoint.
  endpoint_public_access        = false
  endpoint_private_access_cidrs = var.eks_endpoint_private_access_cidrs

  bootstrap_cluster_creator_admin_permissions = true
  cluster_admin_principal_arns                = var.eks_cluster_admin_principal_arns

  enabled_cluster_log_types  = var.eks_enabled_cluster_log_types
  cluster_log_retention_days = var.eks_cluster_log_retention_days

  kms_key_deletion_window_days = 7

  node_groups = var.eks_node_groups

  # No NAT: restrict node egress to the VPC and S3 (gateway endpoint).
  node_egress_cidr_blocks     = [module.vpc.vpc_cidr_block]
  node_egress_prefix_list_ids = { s3 = module.vpc_endpoints.s3_prefix_list_id }

  # Nodes must not boot before the endpoints they depend on exist.
  node_group_dependencies = module.vpc_endpoints.endpoint_ids

  tags = var.tags
}
