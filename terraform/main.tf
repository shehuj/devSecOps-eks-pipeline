# Module orchestration — ordered by dependency chain:
#   vpc → eks → iam (needs EKS OIDC) → addons (needs IRSA roles); ecr is independent

data "aws_caller_identity" "current" {}

# Looked up here rather than via module.iam (which depends on module.eks) to keep
# the eks ↔ iam module graph acyclic for scanners.
data "aws_iam_role" "github_actions" {
  name = var.existing_github_actions_role_name
}

locals {
  # Cluster admins: the CI role (always) plus any listed humans/roles
  cluster_admin_arns = distinct(concat(
    [data.aws_iam_role.github_actions.arn],
    [for p in var.cluster_admin_principals : "arn:aws:iam::${data.aws_caller_identity.current.account_id}:${p}"],
  ))
}

module "vpc" {
  source                   = "./modules/vpc"
  project_name             = var.project_name
  environment              = var.environment
  aws_region               = var.aws_region
  single_nat_gateway       = var.single_nat_gateway
  kms_deletion_window_days = var.kms_deletion_window_days
  flow_log_retention_days  = var.flow_log_retention_days
}

module "eks" {
  source                     = "./modules/eks"
  project_name               = var.project_name
  environment                = var.environment
  aws_region                 = var.aws_region
  cluster_version            = var.eks_cluster_version
  vpc_id                     = module.vpc.vpc_id
  private_subnet_ids         = module.vpc.private_subnet_ids
  public_access_cidrs        = var.cluster_endpoint_public_access_cidrs
  cluster_admin_arns         = local.cluster_admin_arns
  cluster_log_retention_days = var.cluster_log_retention_days
  enable_container_insights  = var.enable_container_insights
  kms_deletion_window_days   = var.kms_deletion_window_days
  node_instance_types        = var.node_instance_types
  node_capacity_type         = var.node_capacity_type
  cluster_log_types          = var.cluster_log_types
  node_desired_size          = var.node_desired_size
  node_min_size              = var.node_min_size
  node_max_size              = var.node_max_size
}

module "iam" {
  source                            = "./modules/iam"
  project_name                      = var.project_name
  environment                       = var.environment
  aws_region                        = var.aws_region
  existing_github_actions_role_name = var.existing_github_actions_role_name
  app_namespace                     = var.environment # the app deploys into a namespace named after the environment
  eks_oidc_provider_url             = module.eks.oidc_provider_url
  eks_oidc_provider_arn             = module.eks.oidc_provider_arn
}

module "addons" {
  count  = var.install_cluster_addons ? 1 : 0
  source = "./modules/addons"

  cluster_name                 = module.eks.cluster_name
  aws_region                   = var.aws_region
  vpc_id                       = module.vpc.vpc_id
  lb_controller_role_arn       = module.iam.lb_controller_role_arn
  cluster_autoscaler_role_arn  = module.iam.cluster_autoscaler_role_arn
  cluster_autoscaler_image_tag = var.cluster_autoscaler_image_tag

  # Wait for nodes, core add-ons and admin access entries before Helm installs
  depends_on = [module.eks]
}

# One ECR repo for all environments: build once, promote the same digest.
# Owned by the dev stack (manage_shared_resources = true); staging/prod reuse it.
module "ecr" {
  count                    = var.manage_shared_resources ? 1 : 0
  source                   = "./modules/ecr"
  project_name             = var.project_name
  environment              = var.environment
  kms_deletion_window_days = var.kms_deletion_window_days
}

moved {
  from = module.ecr
  to   = module.ecr[0]
}

# ── Adopt the control-plane log group EKS auto-created for pre-existing clusters ──
import {
  for_each = var.adopt_existing_cluster_log_group ? toset(["adopt"]) : toset([])
  to       = module.eks.aws_cloudwatch_log_group.cluster
  id       = "/aws/eks/${var.project_name}-${var.environment}/cluster"
}

# ── Cost guardrail ─────────────────────────────────────────────────────────────
resource "aws_budgets_budget" "monthly" {
  count        = var.monthly_budget_usd > 0 ? 1 : 0
  name         = "${var.project_name}-${var.environment}-monthly"
  budget_type  = "COST"
  limit_amount = tostring(var.monthly_budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  cost_filter {
    name   = "TagKeyValue"
    values = [format("user:Environment$%s", var.environment)] # cost-allocation tag (activate it in Billing)
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = var.budget_alert_emails
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = var.budget_alert_emails
  }
}
