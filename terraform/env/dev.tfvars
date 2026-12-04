# Dev — cost-optimised. No secrets in this file; it is committed.
environment                       = "dev"
existing_github_actions_role_name = "talatwo-github-actions" # shared with the talatwo repo; permissions: iam/github-actions-policy.json.tpl
single_nat_gateway                = true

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

# One-time: imports the log group EKS auto-created for the existing dev cluster.
# Set back to false after the first successful apply (and before any destroy/re-create),
# otherwise a fresh create fails trying to import a log group that no longer exists.
adopt_existing_cluster_log_group = true
