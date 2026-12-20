# ZENVIK EKS Platform: Architecture and Design Decisions

Region: `ap-south-1` (Mumbai) · Environment wired: `terraform/environments/dev`

## 1. Overview

```
                       VPC 10.20.0.0/16  (existing, unchanged)
 ┌───────────────────────────────────────────────────────────────────────────┐
 │  ap-south-1a                              ap-south-1b                      │
 │  ┌─────────────────────┐                 ┌─────────────────────┐           │
 │  │ public 10.20.1.0/24 │                 │ public 10.20.2.0/24 │──► IGW    │
 │  └─────────────────────┘                 └─────────────────────┘           │
 │  ┌─────────────────────┐                 ┌─────────────────────┐           │
 │  │ private 10.20.11/24 │                 │ private 10.20.12/24 │  no NAT   │
 │  │  • EKS control-plane│                 │  • EKS control-plane│  no 0/0   │
 │  │    ENIs             │                 │    ENIs             │  route    │
 │  │  • managed nodes    │                 │  • managed nodes    │           │
 │  │  • VPC endpoint ENIs│                 │  (endpoint ENIs if  │           │
 │  │    ec2/ecr.api/     │                 │   az_count = 2)     │           │
 │  │    ecr.dkr/sts      │                 │                     │           │
 │  └─────────────────────┘                 └─────────────────────┘           │
 │            private route table ──► S3 Gateway endpoint (free)              │
 └───────────────────────────────────────────────────────────────────────────┘
         EKS API endpoint: PRIVATE only (resolvable/reachable inside the VPC)
```

| Module | Path | Purpose |
|---|---|---|
| `vpc` | `terraform/modules/vpc` | Existing VPC. Only **outputs** were added (`vpc_cidr_block`, `private_route_table_id`, `public_route_table_id`). |
| `vpc-endpoints` | `terraform/modules/vpc-endpoints` | **New.** Interface and gateway endpoints that private workloads need without NAT. |
| `eks` | `terraform/modules/eks` | **New.** Cluster, IAM, KMS, security groups, managed node groups, add-ons and IRSA. |

`terraform plan` against the live dev state shows **36 to add, 0 to change, 0 to destroy**. The deployed VPC is not modified.

## 2. Networking without a NAT Gateway

The private subnets have **no internet route**. Every outbound dependency of the cluster therefore has to be satisfied inside AWS's network:

| Dependency | Why it is needed | Provided by |
|---|---|---|
| ECR API | Image manifest and auth token for add-ons and your images | `ecr.api` interface endpoint |
| ECR registry | Docker registry protocol | `ecr.dkr` interface endpoint |
| S3 | ECR stores image **layers** in S3 | S3 **gateway** endpoint (free) |
| EC2 API | VPC CNI (`aws-node`) allocates ENIs and IPs for pods | `ec2` interface endpoint |
| STS | IRSA: pods (including `aws-node`) exchange OIDC tokens for IAM credentials | `sts` interface endpoint |
| EKS API server | kubelet and pods talk to the control plane | Private cluster endpoint (EKS-managed private hosted zone; needs VPC DNS support and hostnames, both already enabled) |
| DNS, NTP, IMDS | Base OS | Amazon-provided, link-local; no endpoint needed |

**Not needed for the default setup** (add to `vpc_interface_endpoints` when required):

| Endpoint | Add when you use |
|---|---|
| `logs` | Container log shipping (Fluent Bit or CloudWatch agent) from nodes |
| `elasticloadbalancing` | AWS Load Balancer Controller |
| `eks-auth` | EKS Pod Identity (alternative to IRSA) |
| `eks` | Tools on nodes that call the EKS API (managed node groups get their bootstrap config in user data, so they do not need it) |
| `ssm`, `ssmmessages`, `ec2messages` | Session Manager access to nodes (`enable_node_ssm = true`) |
| `autoscaling` | Cluster Autoscaler |
| `kms` | Workloads calling KMS directly. EKS secrets encryption is done by the control plane, so it does **not** need this. |

> **Consequence:** nodes can pull images **only from ECR in ap-south-1**. Images from Docker Hub, Quay, GHCR or registry.k8s.io will fail with `ImagePullBackOff`. Mirror them into ECR, or set up **ECR pull-through cache** rules: ECR fetches from upstream on AWS's side, so this works from private subnets.

Control plane logs are delivered by the EKS service itself and do not need a `logs` endpoint.

## 3. EKS control plane

| Setting | Value | Reason |
|---|---|---|
| Endpoint access | private = `true`, public = `false` | API is not reachable from the internet. |
| Authentication mode | `API` (access entries) | No `aws-auth` ConfigMap to corrupt. Access is managed through the AWS API, so Terraform never has to reach the private Kubernetes endpoint. |
| Secrets encryption | Envelope encryption with a dedicated customer-managed KMS key (rotation on) | Defense in depth for Kubernetes Secrets in etcd. The cluster role gets only `Encrypt`, `Decrypt`, `ListGrants` and `DescribeKey` on that one key. |
| Upgrade policy | `STANDARD` | Extended support costs about 6x the control plane price ($0.60/hr instead of $0.10/hr). |
| Self-managed add-ons | Disabled (`bootstrap_self_managed_addons = false`) | `vpc-cni`, `kube-proxy` and `coredns` are installed as **EKS managed add-ons** under Terraform control, so they can be upgraded predictably. |
| Control plane logs | `audit` and `authenticator`, 7-day retention (dev) | Security-relevant logs at low ingestion cost. The log group is pre-created so retention is not "never expire". |
| Deletion protection | Off by default (module variable) | Turn on for prod. |

## 4. Worker nodes

* **Managed node group** `general`: 2 × `t3.medium` (min 1, max 3), Amazon Linux 2023, **private subnets only**, no public IPs.
* **Launch template**:
  * **IMDSv2 required, hop limit 1.** Pods that don't use host networking cannot read the node role's credentials. Pods get AWS access through IRSA.
  * Root volume: 30 GiB gp3, **encrypted**.
  * Detailed monitoring is off (it costs extra).
* **Node auto-repair** is enabled (free).
* `desired_size` is ignored after creation, so an autoscaler or manual scaling isn't reverted by Terraform.
* Node groups wait for the VPC endpoints (`node_group_dependencies`). Otherwise a node that boots before the endpoints exist could not join, and creation would fail after a long timeout.

## 5. IAM (least privilege)

| Role | Trusted by | Permissions |
|---|---|---|
| Cluster role | `eks.amazonaws.com` | `AmazonEKSClusterPolicy`, plus an inline policy scoped to the secrets KMS key |
| Node role | `ec2.amazonaws.com` | `AmazonEKSWorkerNodePolicy`, `AmazonEC2ContainerRegistryPullOnly` (pull-only; narrower than `ReadOnly`) |
| VPC CNI role (IRSA) | OIDC, only `system:serviceaccount:kube-system:aws-node` with audience `sts.amazonaws.com` | `AmazonEKS_CNI_Policy` |

The CNI's ENI-management permissions are **not** on the node role, so a compromised pod or node process cannot use them. `enable_irsa_for_vpc_cni = false` reverts to the traditional setup, with the CNI policy on the node role. The OIDC provider is created so future workloads can get their own IRSA roles (`oidc_provider_arn` output).

## 6. Security groups

| SG | Rule | Port | Peer |
|---|---|---|---|
| **cluster** (control plane ENIs) | ingress | 443 | node SG |
| | ingress | 443 | `endpoint_private_access_cidrs` (bastion/VPN; empty by default) |
| | egress | 443, 1025-65535 | node SG |
| **node** (only SG on nodes) | ingress | all | self (pod-to-pod, CoreDNS) |
| | ingress | 443, 1025-65535 (includes 10250 kubelet) | cluster SG |
| | egress | all | VPC CIDR `10.20.0.0/16` (API, endpoints, other nodes) |
| | egress | 443 | S3 managed prefix list (ECR layers) |
| **vpce** (interface endpoints) | ingress | 443 | VPC CIDR |

Node egress to `0.0.0.0/0` is deliberately left out, because there is no route for it. Set `node_allow_all_egress = true` if a NAT Gateway is added later.

## 7. Cost (dev, approximate on-demand, ap-south-1)

| Item | Estimate / month |
|---|---|
| EKS control plane | ~$73 ($0.10/hr) |
| 2 × t3.medium nodes | ~$65 |
| 2 × 30 GiB gp3 | ~$5 |
| 4 interface endpoints × 1 AZ | ~$30-35 (doubles with `vpc_endpoint_az_count = 2`), plus about $0.01/GB processed |
| S3 gateway endpoint | free |
| KMS key | ~$1, plus requests |
| CloudWatch logs (audit, authenticator) | usage-based |
| **Total** | **~$175 / month** |

Verify the figures in the AWS Pricing Calculator.

**Ways to reduce it:** SPOT capacity for dev nodes, `desired_size = 1`, or scaling the node group to 0 outside working hours. The control plane is billed even when idle.

**NAT vs endpoints:** a single NAT Gateway costs about $41/month plus $0.056/GB. That is similar to four single-AZ endpoints. Endpoints were chosen because they keep the subnets truly private (no internet egress) and avoid NAT data-processing charges on ECR pulls. Each extra endpoint adds about $8/month per AZ, so keep the list minimal.

## 8. Operating a private cluster

The API endpoint is reachable **only from inside the VPC** (or from networks connected to it). `kubectl` from a laptop will not work. Options:

1. A small bastion instance in a private subnet with SSM Session Manager (needs the `ssm*` endpoints), plus `eks_endpoint_private_access_cidrs`.
2. Client VPN or Site-to-Site VPN into the VPC.
3. CI runners (CodeBuild or self-hosted) inside the VPC.

Then run `aws eks update-kubeconfig --region ap-south-1 --name zenvik-platform-dev` (see the `eks_configure_kubectl` output).

Terraform itself uses only AWS APIs (including access entries), so it can create and manage the cluster from outside the VPC.

## 9. Known limitations and follow-ups

* State is local (`terraform.tfstate`). Move it to an S3 backend with locking before team use.
* `environments/prod` is still empty. Mirror dev, with `vpc_endpoint_az_count = 2`, `deletion_protection = true`, longer log retention and `kms_key_deletion_window_days = 30`.
* VPC subnets are not tagged `kubernetes.io/cluster/<name>`. This is not required by EKS, and avoiding it keeps the VPC untouched. Add the tag only if multiple clusters share the subnets and the Load Balancer Controller needs to tell them apart.
* `t3.medium` with the default VPC CNI supports 17 pods per node. Enable prefix delegation (vpc-cni `configuration_values`) if more pod density is needed.
