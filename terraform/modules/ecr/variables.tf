variable "project_name" {
  description = "Project name for resource naming"
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "kms_deletion_window_days" {
  description = "KMS key deletion waiting period"
  type        = number
  default     = 30
}
