################################################################################
# VPC Endpoints
#
# The private subnets have no NAT Gateway, so anything running there (EKS
# worker nodes in particular) can only reach AWS APIs through VPC endpoints.
#
# - S3 is a *Gateway* endpoint: free, attached to the private route table.
#   Required because ECR stores image layers in S3.
# - Everything else is an *Interface* endpoint (PrivateLink): billed per hour
#   per AZ plus per GB processed, so the list is kept to the minimum by default.
################################################################################

data "aws_region" "current" {}

locals {
  region = data.aws_region.current.region
}

resource "aws_security_group" "endpoints" {
  count = length(var.interface_endpoints) > 0 ? 1 : 0

  name_prefix = "${var.name}-vpce-"
  description = "Allow HTTPS from inside the VPC to interface VPC endpoints"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, {
    Name = "${var.name}-vpce"
  })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "endpoints_https_cidr" {
  for_each = length(var.interface_endpoints) > 0 ? toset(var.allowed_cidr_blocks) : toset([])

  security_group_id = aws_security_group.endpoints[0].id
  description       = "HTTPS from ${each.value}"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = each.value
}

# Interface endpoints only ever receive traffic; no egress rule is needed
# (security groups are stateful, so responses are allowed automatically).

resource "aws_vpc_endpoint" "interface" {
  for_each = toset(var.interface_endpoints)

  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${local.region}.${each.value}"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = var.interface_endpoint_subnet_ids
  security_group_ids  = [aws_security_group.endpoints[0].id]
  private_dns_enabled = true

  tags = merge(var.tags, {
    Name = "${var.name}-${replace(each.value, ".", "-")}"
  })
}

resource "aws_vpc_endpoint" "s3" {
  count = var.enable_s3_gateway_endpoint ? 1 : 0

  vpc_id            = var.vpc_id
  service_name      = "com.amazonaws.${local.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = var.gateway_route_table_ids

  tags = merge(var.tags, {
    Name = "${var.name}-s3"
  })
}
