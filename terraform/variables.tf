variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Project name used for resource naming and tagging"
  type        = string
  default     = "talatwo"
}

variable "environment" {
  description = "Environment name (dev, staging, prod). Also the Kubernetes namespace the app deploys into."
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging, prod."
  }
}

variable "github_org" {
  description = "GitHub organization or username for OIDC trust policy"
  type        = string
  default     = "shehuj"
}

variable "github_repo" {
  description = "GitHub repository name"
  type        = string
  default     = "devsecops-eks-pipeline"
}

variable "existing_github_actions_role_name" {
  description = "Name of the pre-existing IAM role GitHub Actions assumes for this environment (not managed by this Terraform)"
  type        = string
  default     = "talatwo-github-actions"
}

# ── EKS ──────────────────────────────────────────────────────────────────────

variable "eks_cluster_version" {
  description = "Kubernetes version for the EKS cluster"
  type        = string
  default     = "1.37" # EKS standard support until 2027-11-30
}

variable "cluster_endpoint_public_access_cidrs" {
  description = <<-EOT
    CIDRs allowed to reach the public EKS API endpoint. GitHub-hosted runners have no
    fixed IPs, so 0.0.0.0/0 is the default; for prod, restrict this to your office/VPN
    and run deploys from self-hosted runners inside the VPC (or GitHub larger runners
    with static IPs).
  EOT
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "cluster_admin_principals" {
  description = <<-EOT
    Extra IAM principals granted cluster-admin via EKS access entries, written relative
    to the account (no account ID in the repo), e.g. ["user/alice", "role/SSOAdmin"].
    The GitHub Actions role (existing_github_actions_role_name) is always included.
    Whoever runs `terraform apply` locally must be listed here: the Helm add-ons are
    installed through the Kubernetes API during the apply.
  EOT
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for p in var.cluster_admin_principals : can(regex("^(user|role)/[\\w+=,.@/-]+$", p))])
    error_message = "Each entry must look like \"user/<name>\" or \"role/<name>\"."
  }
}

variable "node_instance_types" {
  description = "EC2 instance types for EKS worker nodes. Use one size (same vCPU/memory) — Cluster Autoscaler assumes identical nodes within a group."
  type        = list(string)
  default     = ["t3.medium"]
}

variable "node_capacity_type" {
  description = "ON_DEMAND or SPOT. SPOT is ~60-70% cheaper but nodes can be reclaimed with 2 minutes' notice — dev/staging only."
  type        = string
  default     = "ON_DEMAND"

  validation {
    condition     = contains(["ON_DEMAND", "SPOT"], var.node_capacity_type)
    error_message = "node_capacity_type must be ON_DEMAND or SPOT."
  }
}

variable "node_desired_size" {
  description = "Initial number of EKS worker nodes (Cluster Autoscaler adjusts it afterwards)"
  type        = number
  default     = 2
}

variable "node_min_size" {
  description = "Minimum number of EKS worker nodes"
  type        = number
  default     = 1
}

variable "node_max_size" {
  description = "Maximum number of EKS worker nodes"
  type        = number
  default     = 3
}

variable "cluster_log_types" {
  description = "EKS control-plane log types sent to CloudWatch. 'audit' is usually the largest by volume."
  type        = list(string)
  default     = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
}

variable "cluster_log_retention_days" {
  description = "Retention for the EKS control-plane log group"
  type        = number
  default     = 365
}

variable "adopt_existing_cluster_log_group" {
  description = "Import the control-plane log group EKS auto-created before Terraform managed it. Set true only for clusters created before this setting existed (dev); false for new environments."
  type        = bool
  default     = false
}

variable "install_cluster_addons" {
  description = "Install AWS Load Balancer Controller, metrics-server and Cluster Autoscaler via Helm. Set false if they are managed elsewhere."
  type        = bool
  default     = true
}

variable "enable_container_insights" {
  description = "Install the amazon-cloudwatch-observability add-on (Container Insights metrics + logs)"
  type        = bool
  default     = true
}

# ── Networking ───────────────────────────────────────────────────────────────

variable "flow_log_retention_days" {
  description = "Retention for VPC flow logs in CloudWatch"
  type        = number
  default     = 365
}

variable "single_nat_gateway" {
  description = "Use one NAT gateway for all AZs (cheaper, but an AZ outage cuts egress for every private subnet). Set false in prod for one NAT per AZ."
  type        = bool
  default     = true
}

variable "manage_shared_resources" {
  description = "Create account-wide shared resources (ECR repo, ECR registry scanning config). Exactly one environment per account should set this — dev by default."
  type        = bool
  default     = true
}

# ── Security / cost ──────────────────────────────────────────────────────────

variable "kms_deletion_window_days" {
  description = "Waiting period before a scheduled KMS key deletion completes"
  type        = number
  default     = 30
}

variable "monthly_budget_usd" {
  description = "Monthly AWS cost budget for this environment; alerts at 80% actual and 100% forecast. 0 disables the budget."
  type        = number
  default     = 0
}

variable "budget_alert_emails" {
  description = "Email addresses that receive budget alerts"
  type        = list(string)
  default     = []
}

variable "cluster_autoscaler_image_tag" {
  description = "Cluster Autoscaler image tag — its minor version must match eks_cluster_version"
  type        = string
  default     = "v1.37.0"

  validation {
    condition     = startswith(var.cluster_autoscaler_image_tag, "v${var.eks_cluster_version}.")
    error_message = "cluster_autoscaler_image_tag must match eks_cluster_version (e.g. v1.37.x for 1.37)."
  }
}
