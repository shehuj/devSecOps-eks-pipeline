# Staging — prod topology at smaller scale. No secrets in this file; it is committed.
environment                       = "staging"
existing_github_actions_role_name = "staging-GitHubActionsRole"
manage_shared_resources           = false # ECR repo is owned by the dev stack
single_nat_gateway                = true
node_instance_types               = ["t3.large"]
node_desired_size                 = 2
node_min_size                     = 2
node_max_size                     = 4
