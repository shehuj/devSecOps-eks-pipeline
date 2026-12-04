data "aws_caller_identity" "current" {}

locals {
  cluster_name = "${var.project_name}-${var.environment}"
  oidc_issuer  = replace(var.eks_oidc_provider_url, "https://", "")
}

# ── GitHub Actions IAM Role (pre-existing) ─────────────────────────────────────
# Not managed here. Production guidance: one role per environment, trust policy
# restricted to `repo:<org>/<repo>:environment:<env>`, least-privilege permissions.

data "aws_iam_role" "github_actions" {
  name = var.existing_github_actions_role_name
}

# ── IRSA helper: one trust policy per (namespace, service account) ─────────────

data "aws_iam_policy_document" "irsa_assume" {
  for_each = {
    app                = "${var.app_namespace}:${var.app_service_account}"
    lb_controller      = "kube-system:aws-load-balancer-controller"
    cluster_autoscaler = "kube-system:cluster-autoscaler"
  }

  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [var.eks_oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_issuer}:sub"
      values   = ["system:serviceaccount:${each.value}"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_issuer}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

# ── App IRSA Role ──────────────────────────────────────────────────────────────
# Trusts the flask-store service account in this environment's namespace. The app
# makes no AWS calls today, so no permissions are attached — add least-privilege
# policies here when it needs AWS access (e.g. Secrets Manager for REDIS_URL).

resource "aws_iam_role" "app_irsa" {
  name               = "${local.cluster_name}-app-irsa-role"
  assume_role_policy = data.aws_iam_policy_document.irsa_assume["app"].json

  tags = {
    Name = "${local.cluster_name}-app-irsa-role"
  }
}

# ── AWS Load Balancer Controller ───────────────────────────────────────────────
# Policy is the upstream iam_policy.json for the controller version installed in
# modules/addons — update both together.

resource "aws_iam_policy" "lb_controller" {
  name        = "${local.cluster_name}-aws-load-balancer-controller"
  description = "AWS Load Balancer Controller (upstream iam_policy.json)"
  policy      = file("${path.module}/policies/aws-load-balancer-controller.json")
}

resource "aws_iam_role" "lb_controller" {
  name               = "${local.cluster_name}-lb-controller-irsa"
  assume_role_policy = data.aws_iam_policy_document.irsa_assume["lb_controller"].json
}

resource "aws_iam_role_policy_attachment" "lb_controller" {
  role       = aws_iam_role.lb_controller.name
  policy_arn = aws_iam_policy.lb_controller.arn
}

# ── Cluster Autoscaler ─────────────────────────────────────────────────────────
# Mutating actions are limited to ASGs tagged for this cluster (EKS managed node
# groups apply k8s.io/cluster-autoscaler/<cluster>=owned automatically).

data "aws_iam_policy_document" "cluster_autoscaler" {
  statement {
    sid    = "Describe"
    effect = "Allow"
    actions = [
      "autoscaling:DescribeAutoScalingGroups",
      "autoscaling:DescribeAutoScalingInstances",
      "autoscaling:DescribeLaunchConfigurations",
      "autoscaling:DescribeScalingActivities",
      "autoscaling:DescribeTags",
      "ec2:DescribeImages",
      "ec2:DescribeInstanceTypes",
      "ec2:DescribeLaunchTemplateVersions",
      "ec2:GetInstanceTypesFromInstanceRequirements",
    ]
    resources = ["*"] # these Describe/Get APIs do not support resource-level permissions
  }

  statement {
    sid       = "DescribeOwnNodeGroups"
    effect    = "Allow"
    actions   = ["eks:DescribeNodegroup"]
    resources = ["arn:aws:eks:${var.aws_region}:${data.aws_caller_identity.current.account_id}:nodegroup/${local.cluster_name}/*/*"]
  }

  statement {
    sid    = "ScaleOwnNodeGroups"
    effect = "Allow"
    actions = [
      "autoscaling:SetDesiredCapacity",
      "autoscaling:TerminateInstanceInAutoScalingGroup",
    ]
    resources = ["arn:aws:autoscaling:${var.aws_region}:${data.aws_caller_identity.current.account_id}:autoScalingGroup:*"]
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/k8s.io/cluster-autoscaler/${local.cluster_name}"
      values   = ["owned"]
    }
  }
}

resource "aws_iam_policy" "cluster_autoscaler" {
  name   = "${local.cluster_name}-cluster-autoscaler"
  policy = data.aws_iam_policy_document.cluster_autoscaler.json
}

resource "aws_iam_role" "cluster_autoscaler" {
  name               = "${local.cluster_name}-cluster-autoscaler-irsa"
  assume_role_policy = data.aws_iam_policy_document.irsa_assume["cluster_autoscaler"].json
}

resource "aws_iam_role_policy_attachment" "cluster_autoscaler" {
  role       = aws_iam_role.cluster_autoscaler.name
  policy_arn = aws_iam_policy.cluster_autoscaler.arn
}
