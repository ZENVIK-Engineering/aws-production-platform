################################################################################
# IAM Roles for Service Accounts (IRSA)
#
# The OIDC provider is free and lets individual pods assume narrowly-scoped
# IAM roles through STS (reachable here via the "sts" interface endpoint).
################################################################################

resource "aws_iam_openid_connect_provider" "this" {
  url            = aws_eks_cluster.this.identity[0].oidc[0].issuer
  client_id_list = ["sts.amazonaws.com"]

  tags = var.tags
}

locals {
  oidc_issuer_host = replace(aws_eks_cluster.this.identity[0].oidc[0].issuer, "https://", "")
}

# --- VPC CNI (aws-node) --------------------------------------------------------

data "aws_iam_policy_document" "vpc_cni_assume_role" {
  count = var.enable_irsa_for_vpc_cni ? 1 : 0

  statement {
    sid     = "AwsNodeIRSA"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.this.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_issuer_host}:sub"
      values   = ["system:serviceaccount:kube-system:aws-node"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_issuer_host}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "vpc_cni" {
  count = var.enable_irsa_for_vpc_cni ? 1 : 0

  name_prefix        = "${var.cluster_name}-vpc-cni-"
  description        = "IRSA role for the VPC CNI (kube-system/aws-node) in ${var.cluster_name}"
  assume_role_policy = data.aws_iam_policy_document.vpc_cni_assume_role[0].json

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "vpc_cni" {
  count = var.enable_irsa_for_vpc_cni ? 1 : 0

  role       = aws_iam_role.vpc_cni[0].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/AmazonEKS_CNI_Policy"
}
