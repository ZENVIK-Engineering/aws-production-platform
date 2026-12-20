################################################################################
# Security groups
#
# cluster SG  -> attached to the control plane ENIs (in addition to the
#                EKS-managed "cluster primary" SG).
# node SG     -> the ONLY SG on worker nodes (set via the launch template).
#
# Required flows (see https://docs.aws.amazon.com/eks/latest/userguide/sec-group-reqs.html):
#   nodes        -> control plane : tcp/443  (kubelet, pods -> API server)
#   control plane-> nodes         : tcp/10250 (kubelet), tcp/443 + 1025-65535 (webhooks, metrics)
#   node        <-> node          : all       (pod-to-pod, CoreDNS)
#
# Amazon DNS (VPC+2), IMDS and NTP (169.254.x.x) are not filtered by SGs.
################################################################################

resource "aws_security_group" "cluster" {
  name_prefix = "${var.cluster_name}-cluster-"
  description = "EKS control plane ENIs for ${var.cluster_name}"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, {
    Name = "${var.cluster_name}-cluster"
  })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_security_group" "node" {
  name_prefix = "${var.cluster_name}-node-"
  description = "EKS worker nodes for ${var.cluster_name}"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, {
    Name = "${var.cluster_name}-node"
  })

  lifecycle {
    create_before_destroy = true
  }
}

# --- Control plane ingress -----------------------------------------------------

resource "aws_vpc_security_group_ingress_rule" "cluster_from_nodes" {
  security_group_id            = aws_security_group.cluster.id
  description                  = "Nodes to Kubernetes API"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = aws_security_group.node.id
}

# Operators (bastion / VPN / CI runners inside the VPC) reaching the private API.
resource "aws_vpc_security_group_ingress_rule" "cluster_from_cidrs" {
  for_each = toset(var.endpoint_private_access_cidrs)

  security_group_id = aws_security_group.cluster.id
  description       = "Kubernetes API from ${each.value}"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = each.value
}

# --- Control plane egress ------------------------------------------------------

resource "aws_vpc_security_group_egress_rule" "cluster_to_nodes" {
  security_group_id            = aws_security_group.cluster.id
  description                  = "Control plane to kubelet, webhooks and extension API servers"
  ip_protocol                  = "tcp"
  from_port                    = 1025
  to_port                      = 65535
  referenced_security_group_id = aws_security_group.node.id
}

resource "aws_vpc_security_group_egress_rule" "cluster_to_nodes_https" {
  security_group_id            = aws_security_group.cluster.id
  description                  = "Control plane to webhooks on 443"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = aws_security_group.node.id
}

# --- Node ingress --------------------------------------------------------------

resource "aws_vpc_security_group_ingress_rule" "node_self" {
  security_group_id            = aws_security_group.node.id
  description                  = "Node to node (pod networking, CoreDNS)"
  ip_protocol                  = "-1"
  referenced_security_group_id = aws_security_group.node.id
}

resource "aws_vpc_security_group_ingress_rule" "node_from_cluster" {
  security_group_id            = aws_security_group.node.id
  description                  = "Control plane to kubelet, webhooks and extension API servers"
  ip_protocol                  = "tcp"
  from_port                    = 1025
  to_port                      = 65535
  referenced_security_group_id = aws_security_group.cluster.id
}

resource "aws_vpc_security_group_ingress_rule" "node_from_cluster_https" {
  security_group_id            = aws_security_group.node.id
  description                  = "Control plane to webhooks on 443"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  referenced_security_group_id = aws_security_group.cluster.id
}

# --- Node egress ---------------------------------------------------------------
# Default: everything inside the VPC (API server, VPC endpoints, other nodes,
# future data stores) plus HTTPS to S3 via the gateway endpoint prefix list.
# There is no NAT, so 0.0.0.0/0 egress would add nothing but risk; it can be
# switched on with var.node_allow_all_egress if a NAT Gateway is enabled later.

resource "aws_vpc_security_group_egress_rule" "node_vpc" {
  for_each = var.node_allow_all_egress ? toset([]) : toset(var.node_egress_cidr_blocks)

  security_group_id = aws_security_group.node.id
  description       = "All traffic to ${each.value}"
  ip_protocol       = "-1"
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_egress_rule" "node_prefix_lists" {
  # Map with static keys: prefix list IDs are often unknown until apply.
  for_each = var.node_allow_all_egress ? {} : var.node_egress_prefix_list_ids

  security_group_id = aws_security_group.node.id
  description       = "HTTPS to ${each.key} (managed prefix list)"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  prefix_list_id    = each.value
}

resource "aws_vpc_security_group_egress_rule" "node_all" {
  count = var.node_allow_all_egress ? 1 : 0

  security_group_id = aws_security_group.node.id
  description       = "All outbound traffic"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}
