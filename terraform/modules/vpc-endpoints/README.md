# Module: vpc-endpoints

Creates interface endpoints (PrivateLink) and an optional S3 gateway endpoint, so that workloads in subnets **without a NAT Gateway** can reach AWS APIs.

```hcl
module "vpc_endpoints" {
  source = "../../modules/vpc-endpoints"

  name                          = "zenvik-platform-dev"
  vpc_id                        = module.vpc.vpc_id
  interface_endpoints           = ["ec2", "ecr.api", "ecr.dkr", "sts"]
  interface_endpoint_subnet_ids = module.vpc.private_subnet_ids # one subnet per AZ
  allowed_cidr_blocks           = [module.vpc.vpc_cidr_block]
  gateway_route_table_ids       = [module.vpc.private_route_table_id]
}
```

**Cost:** each interface endpoint is billed per hour **per subnet/AZ** (about $0.01/hr), plus data processed. The S3 gateway endpoint is free. Use fewer subnets for non-production environments.

**Outputs:** `interface_endpoint_ids`, `s3_gateway_endpoint_id`, `s3_prefix_list_id`, `security_group_id`, `endpoint_ids`. Pass `endpoint_ids` to dependants such as EKS node groups so they wait for the endpoints.
