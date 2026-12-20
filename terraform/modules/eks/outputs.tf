output "cluster_name" {
  description = "Name of the EKS cluster."
  value       = aws_eks_cluster.this.name
}

output "cluster_arn" {
  description = "ARN of the EKS cluster."
  value       = aws_eks_cluster.this.arn
}

output "cluster_version" {
  description = "Kubernetes version of the control plane."
  value       = aws_eks_cluster.this.version
}

output "cluster_endpoint" {
  description = "Kubernetes API server endpoint (resolvable only inside the VPC when the endpoint is private)."
  value       = aws_eks_cluster.this.endpoint
}

output "cluster_certificate_authority_data" {
  description = "Base64-encoded cluster CA certificate."
  value       = aws_eks_cluster.this.certificate_authority[0].data
}

output "cluster_oidc_issuer_url" {
  description = "OIDC issuer URL of the cluster."
  value       = aws_eks_cluster.this.identity[0].oidc[0].issuer
}

output "oidc_provider_arn" {
  description = "ARN of the IAM OIDC provider, for building IRSA roles."
  value       = aws_iam_openid_connect_provider.this.arn
}

output "cluster_security_group_id" {
  description = "Module-managed security group attached to the control plane ENIs."
  value       = aws_security_group.cluster.id
}

output "cluster_primary_security_group_id" {
  description = "EKS-created cluster primary security group."
  value       = aws_eks_cluster.this.vpc_config[0].cluster_security_group_id
}

output "node_security_group_id" {
  description = "Security group attached to worker nodes."
  value       = aws_security_group.node.id
}

output "cluster_iam_role_arn" {
  description = "ARN of the cluster IAM role."
  value       = aws_iam_role.cluster.arn
}

output "node_iam_role_arn" {
  description = "ARN of the worker node IAM role."
  value       = aws_iam_role.node.arn
}

output "node_iam_role_name" {
  description = "Name of the worker node IAM role."
  value       = aws_iam_role.node.name
}

output "vpc_cni_iam_role_arn" {
  description = "ARN of the VPC CNI IRSA role, if enabled."
  value       = try(aws_iam_role.vpc_cni[0].arn, null)
}

output "kms_key_arn" {
  description = "KMS key ARN used for Secrets encryption."
  value       = local.kms_key_arn
}

output "cloudwatch_log_group_name" {
  description = "Control plane log group name, if logging is enabled."
  value       = try(aws_cloudwatch_log_group.cluster[0].name, null)
}

output "node_groups" {
  description = "Managed node group attributes keyed by node group key."
  value = {
    for k, ng in aws_eks_node_group.this : k => {
      name   = ng.node_group_name
      arn    = ng.arn
      status = ng.status
    }
  }
}
