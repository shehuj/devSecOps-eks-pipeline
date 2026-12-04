variable "project_name" {
  description = "Project name for resource naming"
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "aws_region" {
  description = "AWS region"
  type        = string
}

variable "cluster_version" {
  description = "Kubernetes version for the EKS cluster"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID for the EKS cluster"
  type        = string
}

variable "private_subnet_ids" {
  description = "List of private subnet IDs for EKS node groups"
  type        = list(string)
}

variable "node_instance_types" {
  description = "EC2 instance types for worker nodes (same vCPU/memory size)"
  type        = list(string)
}

variable "node_capacity_type" {
  description = "ON_DEMAND or SPOT"
  type        = string
  default     = "ON_DEMAND"
}

variable "cluster_log_types" {
  description = "Control-plane log types to send to CloudWatch"
  type        = list(string)
  default     = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
}

variable "node_desired_size" {
  description = "Desired number of worker nodes"
  type        = number
}

variable "node_min_size" {
  description = "Minimum number of worker nodes"
  type        = number
}

variable "node_max_size" {
  description = "Maximum number of worker nodes"
  type        = number
}

variable "public_access_cidrs" {
  description = "CIDRs allowed to reach the public API endpoint"
  type        = list(string)
}

variable "cluster_admin_arns" {
  description = "IAM user/role ARNs granted cluster-admin via access entries"
  type        = list(string)
  default     = []
}

variable "cluster_log_retention_days" {
  description = "Retention for the control-plane log group"
  type        = number
  default     = 365
}

variable "enable_container_insights" {
  description = "Install the amazon-cloudwatch-observability add-on"
  type        = bool
  default     = true
}

variable "kms_deletion_window_days" {
  description = "KMS key deletion waiting period"
  type        = number
  default     = 30
}
