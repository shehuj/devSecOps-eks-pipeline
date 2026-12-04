# Production. No secrets in this file; it is committed.
environment                       = "prod"
existing_github_actions_role_name = "talatwo-github-actions" # shared with the talatwo repo; permissions: iam/github-actions-policy.json.tpl
manage_shared_resources           = false                    # ECR repo is owned by the dev stack
single_nat_gateway                = false                    # one NAT per AZ — no single-AZ egress failure
node_instance_types               = ["m6i.large"]
node_desired_size                 = 3
node_min_size                     = 3
node_max_size                     = 9

# Restrict the public API endpoint before go-live (see variables.tf):
# cluster_endpoint_public_access_cidrs = ["203.0.113.0/24"]

# monthly_budget_usd  = 1000
# budget_alert_emails = ["platform-team@example.com"]
