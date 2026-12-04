output "github_actions_role_arn" {
  description = "IAM role ARN for GitHub Actions OIDC — add to GitHub Secrets as AWS_ROLE_ARN"
  value       = data.aws_iam_role.github_actions.arn
}

output "app_irsa_role_arn" {
  description = "IRSA role ARN for Flask app pods"
  value       = aws_iam_role.app_irsa.arn
}

output "lb_controller_role_arn" {
  description = "IRSA role ARN for the AWS Load Balancer Controller"
  value       = aws_iam_role.lb_controller.arn
}

output "cluster_autoscaler_role_arn" {
  description = "IRSA role ARN for Cluster Autoscaler"
  value       = aws_iam_role.cluster_autoscaler.arn
}
