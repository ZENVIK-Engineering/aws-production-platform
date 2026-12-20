################################################################################
# Managed node groups (private subnets only)
################################################################################

# Lets the caller make node groups wait for out-of-module dependencies, chiefly
# the VPC endpoints: without NAT, a node that boots before ecr/ec2/sts/s3
# endpoints exist cannot pull images or join the cluster, and node group
# creation fails after a long timeout.
resource "terraform_data" "node_group_dependencies" {
  input = var.node_group_dependencies
}

resource "aws_launch_template" "node" {
  for_each = var.node_groups

  name_prefix            = "${var.cluster_name}-${each.key}-"
  description            = "EKS managed node group ${each.key} for ${var.cluster_name}"
  update_default_version = true

  # Only the module's node SG. EKS does not add the cluster primary SG when
  # the launch template sets security groups.
  vpc_security_group_ids = [aws_security_group.node.id]

  # IMDSv2 only. A hop limit of 1 stops pods (non-hostNetwork) from reading
  # the node role credentials; pods get AWS access through IRSA instead.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = var.node_metadata_hop_limit
  }

  block_device_mappings {
    device_name = "/dev/xvda" # root device on Amazon Linux 2023 EKS AMIs

    ebs {
      volume_size           = each.value.disk_size
      volume_type           = "gp3"
      encrypted             = true
      kms_key_id            = var.node_ebs_kms_key_arn # null => AWS managed aws/ebs key
      delete_on_termination = true
    }
  }

  monitoring {
    enabled = false # detailed (1-minute) EC2 monitoring is billed separately
  }

  tag_specifications {
    resource_type = "instance"
    tags = merge(var.tags, {
      Name = "${var.cluster_name}-${each.key}"
    })
  }

  tag_specifications {
    resource_type = "volume"
    tags = merge(var.tags, {
      Name = "${var.cluster_name}-${each.key}"
    })
  }

  tags = var.tags

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_eks_node_group" "this" {
  for_each = var.node_groups

  cluster_name           = aws_eks_cluster.this.name
  node_group_name_prefix = "${each.key}-"
  node_role_arn          = aws_iam_role.node.arn
  subnet_ids             = coalesce(each.value.subnet_ids, var.node_subnet_ids)
  version                = aws_eks_cluster.this.version

  ami_type       = each.value.ami_type
  capacity_type  = each.value.capacity_type
  instance_types = each.value.instance_types
  labels         = each.value.labels

  launch_template {
    id      = aws_launch_template.node[each.key].id
    version = aws_launch_template.node[each.key].latest_version
  }

  scaling_config {
    min_size     = each.value.min_size
    max_size     = each.value.max_size
    desired_size = each.value.desired_size
  }

  update_config {
    max_unavailable = each.value.max_unavailable
  }

  node_repair_config {
    enabled = each.value.enable_node_repair
  }

  dynamic "taint" {
    for_each = each.value.taints

    content {
      key    = taint.value.key
      value  = taint.value.value
      effect = taint.value.effect
    }
  }

  tags = var.tags

  lifecycle {
    create_before_destroy = true
    # Allow the Cluster Autoscaler / Karpenter or manual scaling to change
    # the current size without Terraform reverting it.
    ignore_changes = [scaling_config[0].desired_size]
  }

  depends_on = [
    aws_iam_role_policy_attachment.node,
    aws_eks_addon.before_compute,
    aws_vpc_security_group_ingress_rule.cluster_from_nodes,
    aws_vpc_security_group_egress_rule.node_vpc,
    aws_vpc_security_group_egress_rule.node_prefix_lists,
    aws_vpc_security_group_egress_rule.node_all,
    terraform_data.node_group_dependencies,
  ]
}
