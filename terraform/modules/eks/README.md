# Module: eks

Private Amazon EKS cluster with managed node groups, KMS secrets encryption, least-privilege IAM, dedicated security groups, EKS managed add-ons and IRSA.

See [docs/eks-architecture.md](../../../docs/eks-architecture.md) for the design rationale.

## Files

| File | Contents |
|---|---|
| `main.tf` | Cluster, control plane log group, access entries |
| `iam.tf` | Cluster role, node role |
| `kms.tf` | KMS key and alias for Secrets encryption (skipped if `kms_key_arn` is set) |
| `security-groups.tf` | Control plane SG and node SG with explicit rules |
| `node-groups.tf` | Launch templates (IMDSv2, encrypted gp3) and managed node groups |
| `addons.tf` | vpc-cni, kube-proxy, coredns as EKS managed add-ons |
| `irsa.tf` | OIDC provider, VPC CNI IRSA role |

## Usage

```hcl
module "eks" {
  source = "../../modules/eks"

  cluster_name       = "zenvik-platform-dev"
  kubernetes_version = "1.35"

  vpc_id                   = module.vpc.vpc_id
  control_plane_subnet_ids = module.vpc.private_subnet_ids
  node_subnet_ids          = module.vpc.private_subnet_ids

  node_egress_cidr_blocks     = [module.vpc.vpc_cidr_block]
  node_egress_prefix_list_ids = { s3 = module.vpc_endpoints.s3_prefix_list_id }
  node_group_dependencies     = module.vpc_endpoints.endpoint_ids

  node_groups = {
    general = {
      instance_types = ["t3.medium"]
      min_size       = 1
      max_size       = 3
      desired_size   = 2
    }
  }

  tags = { Project = "ZENVIK" }
}
```

## Key inputs

| Name | Default | Notes |
|---|---|---|
| `kubernetes_version` | required | Must be in standard support if `support_type = "STANDARD"` |
| `endpoint_public_access` | `false` | Private-only API by default; `0.0.0.0/0` is rejected |
| `endpoint_private_access_cidrs` | `[]` | Bastion/VPN CIDRs allowed to reach the private API |
| `cluster_admin_principal_arns` | `[]` | Access entries with `AmazonEKSClusterAdminPolicy` |
| `bootstrap_cluster_creator_admin_permissions` | `true` | Creation-time only. Changing it later replaces the cluster. |
| `kms_key_arn` | `null` | `null` creates a dedicated key with rotation |
| `enable_irsa_for_vpc_cni` | `true` | Keeps `AmazonEKS_CNI_Policy` off the node role |
| `node_metadata_hop_limit` | `1` | IMDSv2 hop limit |
| `node_allow_all_egress` | `false` | Turn on only if the subnets have NAT |
| `cluster_addons` | vpc-cni, kube-proxy, coredns | `version = null` uses the AWS default for the cluster version |

All inputs are described in `variables.tf`, and all outputs in `outputs.tf`.

## Requirements

* Terraform >= 1.9, AWS provider >= 6.0.
* Without NAT, the subnets must have VPC endpoints for `ec2`, `ecr.api`, `ecr.dkr` and `sts`, plus an S3 gateway endpoint (see the `vpc-endpoints` module).
