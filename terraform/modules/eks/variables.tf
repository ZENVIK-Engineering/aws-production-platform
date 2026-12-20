################################################################################
# General
################################################################################

variable "cluster_name" {
  description = "Name of the EKS cluster."
  type        = string

  validation {
    condition     = can(regex("^[0-9A-Za-z][A-Za-z0-9\\-_]{0,99}$", var.cluster_name))
    error_message = "cluster_name must be 1-100 characters, start with an alphanumeric character, and contain only letters, digits, hyphens and underscores."
  }
}

variable "kubernetes_version" {
  description = "Kubernetes minor version for the control plane and node groups (e.g. \"1.34\"). Must be in EKS standard support when support_type is STANDARD."
  type        = string
}

variable "support_type" {
  description = "EKS upgrade policy. STANDARD avoids extended-support charges (about 6x the control plane price) by auto-upgrading at end of standard support; EXTENDED keeps the version longer at extra cost."
  type        = string
  default     = "STANDARD"

  validation {
    condition     = contains(["STANDARD", "EXTENDED"], var.support_type)
    error_message = "support_type must be STANDARD or EXTENDED."
  }
}

variable "deletion_protection" {
  description = "Prevent the cluster from being deleted until this is turned off."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Common resource tags."
  type        = map(string)
  default     = {}
}

################################################################################
# Networking
################################################################################

variable "vpc_id" {
  description = "ID of the VPC hosting the cluster."
  type        = string
}

variable "control_plane_subnet_ids" {
  description = "Subnets for the EKS control plane ENIs. Must span at least two AZs; private subnets recommended."
  type        = list(string)

  validation {
    condition     = length(var.control_plane_subnet_ids) >= 2
    error_message = "EKS requires subnets in at least two Availability Zones."
  }
}

variable "node_subnet_ids" {
  description = "Default private subnets for managed node groups (overridable per node group)."
  type        = list(string)

  validation {
    condition     = length(var.node_subnet_ids) >= 1
    error_message = "At least one node subnet is required."
  }
}

variable "service_ipv4_cidr" {
  description = "CIDR for Kubernetes Service IPs. Must not overlap the VPC or any peered network. null lets EKS choose (10.100.0.0/16 or 172.20.0.0/16)."
  type        = string
  default     = null
}

################################################################################
# API endpoint access
################################################################################

variable "endpoint_public_access" {
  description = "Expose the Kubernetes API publicly. Keep false for a private-only endpoint."
  type        = bool
  default     = false
}

variable "endpoint_public_access_cidrs" {
  description = "CIDRs allowed to reach the public endpoint (only used when endpoint_public_access is true)."
  type        = list(string)
  default     = []

  validation {
    condition     = !contains(var.endpoint_public_access_cidrs, "0.0.0.0/0")
    error_message = "Refusing to open the public API endpoint to 0.0.0.0/0."
  }
}

variable "endpoint_private_access_cidrs" {
  description = "Extra CIDRs (bastion, VPN, CI runners inside or connected to the VPC) allowed to reach the private API endpoint on 443. Nodes are always allowed."
  type        = list(string)
  default     = []
}

################################################################################
# Access management
################################################################################

variable "bootstrap_cluster_creator_admin_permissions" {
  description = "Give the IAM principal that creates the cluster an admin access entry. Set false if that principal is also listed in cluster_admin_principal_arns. Only read at cluster creation; changing it later replaces the cluster."
  type        = bool
  default     = true
}

variable "cluster_admin_principal_arns" {
  description = "IAM role/user ARNs that get an access entry with AmazonEKSClusterAdminPolicy."
  type        = list(string)
  default     = []
}

################################################################################
# Encryption
################################################################################

variable "kms_key_arn" {
  description = "Existing KMS key ARN for Kubernetes Secrets encryption. null creates a dedicated key."
  type        = string
  default     = null
}

variable "kms_key_deletion_window_days" {
  description = "Waiting period before a module-created KMS key is deleted."
  type        = number
  default     = 30

  validation {
    condition     = var.kms_key_deletion_window_days >= 7 && var.kms_key_deletion_window_days <= 30
    error_message = "kms_key_deletion_window_days must be between 7 and 30."
  }
}

variable "node_ebs_kms_key_arn" {
  description = "KMS key ARN for node root volumes. null uses the AWS managed aws/ebs key (volumes are always encrypted)."
  type        = string
  default     = null
}

################################################################################
# Logging
################################################################################

variable "enabled_cluster_log_types" {
  description = "Control plane log types sent to CloudWatch Logs (api, audit, authenticator, controllerManager, scheduler). Each type adds ingestion cost."
  type        = list(string)
  default     = ["audit", "authenticator"]

  validation {
    condition = alltrue([
      for t in var.enabled_cluster_log_types :
      contains(["api", "audit", "authenticator", "controllerManager", "scheduler"], t)
    ])
    error_message = "Invalid log type. Allowed: api, audit, authenticator, controllerManager, scheduler."
  }
}

variable "cluster_log_retention_days" {
  description = "Retention for the control plane CloudWatch log group."
  type        = number
  default     = 30
}

################################################################################
# Node groups
################################################################################

variable "node_groups" {
  description = "Managed node groups keyed by short name."
  type = map(object({
    instance_types     = list(string)
    capacity_type      = optional(string, "ON_DEMAND")
    ami_type           = optional(string, "AL2023_x86_64_STANDARD")
    min_size           = number
    max_size           = number
    desired_size       = number
    disk_size          = optional(number, 30)
    max_unavailable    = optional(number, 1)
    enable_node_repair = optional(bool, true)
    labels             = optional(map(string), {})
    subnet_ids         = optional(list(string))
    taints = optional(list(object({
      key    = string
      value  = optional(string)
      effect = string
    })), [])
  }))
  default = {}

  validation {
    condition = alltrue([
      for ng in values(var.node_groups) :
      ng.min_size <= ng.desired_size && ng.desired_size <= ng.max_size && ng.max_size >= 1
    ])
    error_message = "Each node group needs min_size <= desired_size <= max_size and max_size >= 1."
  }

  validation {
    condition     = alltrue([for ng in values(var.node_groups) : contains(["ON_DEMAND", "SPOT"], ng.capacity_type)])
    error_message = "capacity_type must be ON_DEMAND or SPOT."
  }
}

variable "node_metadata_hop_limit" {
  description = "IMDSv2 PUT response hop limit for nodes. 1 blocks pods from reaching node credentials; raise to 2 only for workloads that need IMDS and cannot use IRSA."
  type        = number
  default     = 1
}

variable "node_egress_cidr_blocks" {
  description = "CIDRs nodes may send any traffic to (normally the VPC CIDR, which covers VPC endpoints and the private API endpoint)."
  type        = list(string)
  default     = []
}

variable "node_egress_prefix_list_ids" {
  description = "Managed prefix lists nodes may reach on 443, keyed by a static label, e.g. { s3 = \"pl-xxxx\" } (the S3 gateway endpoint prefix list, needed for ECR image layers)."
  type        = map(string)
  default     = {}
}

variable "node_allow_all_egress" {
  description = "Allow all outbound traffic from nodes (0.0.0.0/0). Only useful once the private subnets have a NAT Gateway."
  type        = bool
  default     = false
}

variable "node_group_dependencies" {
  description = "Values (typically VPC endpoint IDs) that node groups must wait for. Used purely for ordering."
  type        = list(string)
  default     = []
}

variable "enable_node_ssm" {
  description = "Attach AmazonSSMManagedInstanceCore to nodes for Session Manager access. Without NAT this also needs ssm, ssmmessages and ec2messages interface endpoints."
  type        = bool
  default     = false
}

################################################################################
# Add-ons & IRSA
################################################################################

variable "enable_irsa_for_vpc_cni" {
  description = "Give the VPC CNI its own IRSA role instead of putting AmazonEKS_CNI_Policy on the node role."
  type        = bool
  default     = true
}

variable "cluster_addons" {
  description = "EKS managed add-ons keyed by add-on name. version null = AWS default version for the cluster's Kubernetes release."
  type = map(object({
    version              = optional(string)
    configuration_values = optional(string)
    before_compute       = optional(bool, false)
  }))
  default = {
    vpc-cni    = { before_compute = true }
    kube-proxy = { before_compute = true }
    coredns    = {}
  }
}
