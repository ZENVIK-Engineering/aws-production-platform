output "vpc_id" {
  value = module.vpc.vpc_id
}

output "public_subnet_ids" {
  value = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  value = module.vpc.private_subnet_ids
}

output "vpc_endpoint_ids" {
  description = "Interface endpoint IDs keyed by service."
  value       = module.vpc_endpoints.interface_endpoint_ids
}

output "s3_gateway_endpoint_id" {
  description = "S3 gateway endpoint ID."
  value       = module.vpc_endpoints.s3_gateway_endpoint_id
}

output "eks_cluster_name" {
  description = "EKS cluster name."
  value       = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  description = "Private Kubernetes API endpoint."
  value       = module.eks.cluster_endpoint
}

output "eks_cluster_certificate_authority_data" {
  description = "Base64-encoded cluster CA certificate."
  value       = module.eks.cluster_certificate_authority_data
}

output "eks_oidc_provider_arn" {
  description = "IAM OIDC provider ARN for IRSA."
  value       = module.eks.oidc_provider_arn
}

output "eks_node_security_group_id" {
  description = "Worker node security group ID."
  value       = module.eks.node_security_group_id
}

output "eks_cluster_security_group_id" {
  description = "Control plane security group ID."
  value       = module.eks.cluster_security_group_id
}

output "eks_node_iam_role_arn" {
  description = "Worker node IAM role ARN."
  value       = module.eks.node_iam_role_arn
}

output "eks_kms_key_arn" {
  description = "KMS key ARN for Secrets encryption."
  value       = module.eks.kms_key_arn
}

output "eks_configure_kubectl" {
  description = "Command to configure kubectl (must run from a host that can reach the private endpoint)."
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}
