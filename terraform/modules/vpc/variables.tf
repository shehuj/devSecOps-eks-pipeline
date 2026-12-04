variable "project_name" {
  description = "Project name for resource naming"
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "aws_region" {
  description = "AWS region — used to derive AZ names"
  type        = string
}

variable "single_nat_gateway" {
  description = "Use one NAT gateway for all AZs instead of one per AZ"
  type        = bool
  default     = true
}

variable "kms_deletion_window_days" {
  description = "KMS key deletion waiting period"
  type        = number
  default     = 30
}

variable "flow_log_retention_days" {
  description = "Retention for VPC flow logs in CloudWatch"
  type        = number
  default     = 365
}
