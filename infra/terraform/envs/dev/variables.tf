variable "project" {
  description = "Project name, used in resource names and tags."
  type        = string
  default     = "ticketrush"
}

variable "environment" {
  description = "Environment name (dev, staging, prod)."
  type        = string
  default     = "dev"
}

variable "region" {
  description = "AWS region. ap-southeast-1 (Singapore) is the closest region to Vietnam."
  type        = string
  default     = "ap-southeast-1"
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC."
  type        = string
  default     = "10.20.0.0/16"
}

variable "kubernetes_version" {
  description = "EKS control plane version. Check supported versions before changing."
  type        = string
  default     = "1.34"
}

variable "node_instance_types" {
  description = "Instance types for the EKS managed node group."
  type        = list(string)
  default     = ["t3.medium"]
}

variable "node_capacity_type" {
  description = "ON_DEMAND or SPOT. SPOT is much cheaper for a lab but nodes can be reclaimed."
  type        = string
  default     = "SPOT"

  validation {
    condition     = contains(["ON_DEMAND", "SPOT"], var.node_capacity_type)
    error_message = "node_capacity_type must be ON_DEMAND or SPOT."
  }
}

variable "node_desired_size" {
  description = "Desired number of worker nodes."
  type        = number
  default     = 2
}

variable "db_instance_class" {
  description = "RDS instance class."
  type        = string
  default     = "db.t4g.micro"
}

variable "db_multi_az" {
  description = "Run a standby replica in a second AZ. Doubles RDS cost; enable to test failover."
  type        = bool
  default     = false
}

variable "monthly_budget_usd" {
  description = "AWS Budgets alert threshold for this account (USD)."
  type        = number
  default     = 20
}

variable "budget_alert_email" {
  description = "Email that receives budget alerts."
  type        = string
}

variable "cluster_admin_cidrs" {
  description = "CIDRs allowed to reach the public EKS API endpoint, e.g. [\"203.0.113.7/32\"] (curl -s https://checkip.amazonaws.com)."
  type        = list(string)

  validation {
    condition     = length(var.cluster_admin_cidrs) > 0 && !contains(var.cluster_admin_cidrs, "0.0.0.0/0")
    error_message = "List at least one CIDR and do not open the API to 0.0.0.0/0."
  }
}
