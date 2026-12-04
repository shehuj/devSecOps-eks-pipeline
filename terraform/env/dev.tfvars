# Dev — cost-optimised. No secrets in this file; it is committed.
environment                       = "dev"
existing_github_actions_role_name = "talatwo-github-actions" # shared with the talatwo repo; permissions: iam/github-actions-policy.json.tpl
single_nat_gateway                = true

# Cluster admins in addition to the GitHub Actions role (always included).
# Account-relative names; whoever applies locally must be listed.
cluster_admin_principals = ["user/Parah"]

# ── Cheap dev profile ──────────────────────────────────────────────────────────
# Spot nodes from two same-size (2 vCPU / 4 GiB) pools. Expect occasional node
# reclaims: dev runs 1 replica with no PDB, so the app can blip for ~1 minute.
node_capacity_type  = "SPOT"
node_instance_types = ["t3.medium", "t3a.medium"]
node_desired_size   = 2
node_min_size       = 1
node_max_size       = 3

# No Container Insights; only the low-volume control-plane log types (drops
# "audit", the largest); 30-day log retention instead of 365.
enable_container_insights  = false
cluster_log_types          = ["api", "authenticator"]
cluster_log_retention_days = 30
flow_log_retention_days    = 30
kms_deletion_window_days   = 7

# No dev cluster exists yet, so Terraform creates the control-plane log group itself.
# Only set true (for one apply) when adopting a log group EKS auto-created for a
# cluster that predates Terraform managing it.
adopt_existing_cluster_log_group = false
