output "interface_endpoint_ids" {
  description = "Map of service short name to Interface endpoint ID."
  value       = { for k, v in aws_vpc_endpoint.interface : k => v.id }
}

output "s3_gateway_endpoint_id" {
  description = "ID of the S3 Gateway endpoint, if created."
  value       = try(aws_vpc_endpoint.s3[0].id, null)
}

output "s3_prefix_list_id" {
  description = "Managed prefix list ID for S3 in this region (for security group egress rules)."
  value       = try(aws_vpc_endpoint.s3[0].prefix_list_id, null)
}

output "security_group_id" {
  description = "Security group attached to the interface endpoints."
  value       = try(aws_security_group.endpoints[0].id, null)
}

output "endpoint_ids" {
  description = "All endpoint IDs. Pass to dependants that must wait for endpoints to exist (e.g. EKS node groups)."
  value       = concat(values(aws_vpc_endpoint.interface)[*].id, aws_vpc_endpoint.s3[*].id)
}
