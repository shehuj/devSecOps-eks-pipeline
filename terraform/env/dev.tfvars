# Dev — cost-optimised. No secrets in this file; it is committed.
environment                       = "dev"
existing_github_actions_role_name = "prod-GitHubActionsRole" # TODO: switch to a dev-scoped role
single_nat_gateway                = true
node_instance_type                = "t3.medium"
node_desired_size                 = 2
node_min_size                     = 1
node_max_size                     = 3
# One-time: imports the log group EKS auto-created for the existing dev cluster.
# Set back to false after the first successful apply (and before any destroy/re-create),
# otherwise a fresh create fails trying to import a log group that no longer exists.
adopt_existing_cluster_log_group = true
