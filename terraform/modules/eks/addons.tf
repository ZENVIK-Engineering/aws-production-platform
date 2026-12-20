################################################################################
# EKS managed add-ons
#
# bootstrap_self_managed_addons = false on the cluster, so the core
# networking add-ons exist only as EKS-managed add-ons that Terraform controls.
#
# Add-ons flagged before_compute (vpc-cni, kube-proxy) are installed before
# the node groups so nodes become Ready immediately; the rest (e.g. coredns)
# need running nodes and are installed afterwards.
#
# Every add-on image is pulled from the regional EKS ECR registry, so it
# works through the ecr.api/ecr.dkr/s3 endpoints without internet access.
################################################################################

data "aws_eks_addon_version" "this" {
  for_each = { for k, v in var.cluster_addons : k => v if v.version == null }

  addon_name         = each.key
  kubernetes_version = aws_eks_cluster.this.version
  most_recent        = false # AWS "default" version for this Kubernetes release
}

locals {
  addon_versions = {
    for k, v in var.cluster_addons :
    k => v.version != null ? v.version : data.aws_eks_addon_version.this[k].version
  }

  addon_service_account_role_arns = {
    vpc-cni = var.enable_irsa_for_vpc_cni ? aws_iam_role.vpc_cni[0].arn : null
  }
}

resource "aws_eks_addon" "before_compute" {
  for_each = { for k, v in var.cluster_addons : k => v if v.before_compute }

  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = each.key
  addon_version               = local.addon_versions[each.key]
  configuration_values        = each.value.configuration_values
  service_account_role_arn    = lookup(local.addon_service_account_role_arns, each.key, null)
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  tags = var.tags

  depends_on = [aws_iam_role_policy_attachment.vpc_cni]
}

resource "aws_eks_addon" "this" {
  for_each = { for k, v in var.cluster_addons : k => v if !v.before_compute }

  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = each.key
  addon_version               = local.addon_versions[each.key]
  configuration_values        = each.value.configuration_values
  service_account_role_arn    = lookup(local.addon_service_account_role_arns, each.key, null)
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  tags = var.tags

  depends_on = [aws_eks_node_group.this]
}
