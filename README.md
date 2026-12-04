# DevSecOps EKS Pipeline

End-to-end DevSecOps pipeline: **code → scan → build → sign → deploy** to AWS EKS using Terraform and GitHub Actions.

## Stack

| Layer | Technology |
|-------|-----------|
| App | Python 3.13 Flask (flask-store), gunicorn, Prometheus metrics |
| Container registry | Amazon ECR (`talatwo-flask-store`, shared by all environments) |
| Container orchestration | Amazon EKS (`talatwo-<env>`, Kubernetes 1.37) |
| Cluster add-ons | AWS Load Balancer Controller, metrics-server, Cluster Autoscaler, Container Insights |
| Infrastructure as Code | Terraform >= 1.10, AWS provider ~> 5.0 |
| CI/CD | GitHub Actions (all actions pinned to commit SHAs, Dependabot-managed) |
| Supply chain | Trivy scan gate, CycloneDX SBOM, cosign keyless signing + verification |

## Pipeline Overview

```
Push to dev / main (PRs run the scan stage only)
       │
       ├─ [secret-scan]  TruffleHog — verified secrets
       ├─ [sast]         Bandit — MEDIUM+ severity/confidence gate
       ├─ [sca]          pip-audit — any known CVE in runtime deps fails
       ├─ [iac-scan]     Hadolint + helm lint (all envs) + Checkov gate + Trivy config (SARIF)
       └─ [unit-tests]   pytest, 85% coverage gate
              │
              ▼ (all pass)
       [build-and-push]  build → Trivy gate (fixable CRITICAL/HIGH) → push → cosign sign + SBOM attestation
              │
              ▼
       [deploy dev]      verify signature → helm --atomic by digest → smoke test → auto-rollback
              │  (main only, when repo var ENABLE_PROMOTION=true)
              ▼
       [deploy staging]  same image digest, environment approval
              ▼
       [deploy prod]     same image digest, environment approval
```

## Workflows

| Workflow | Trigger | Purpose |
|----------|---------|---------|
| `workflow-app.yml` | Push to `main`/`dev`, PR, manual, after a successful Infrastructure apply of dev on `main` | Scans → build → sign → deploy dev (→ staging → prod). Re-runs of a released commit reuse its signed image |
| `workflow-deploy.yml` | Called by `workflow-app.yml` | Reusable: verify signature, helm deploy by digest, smoke test, rollback |
| `workflow-infra.yml` | PR / push to `main` (`terraform/**`), manual | Checkov + Trivy → fmt/validate → plan (PR comment) → approved apply. Manual: plan/apply/destroy per environment |
| `workflow-security.yml` | Nightly 02:00 UTC, manual | Gitleaks history, pip-audit, OWASP DepCheck, Trivy on latest ECR image, full Checkov |
| `workflow-cleanup.yml` | Manual only | Per-environment teardown: undeploy → (dev) drain ECR → terraform destroy → optional backend wipe |

## Repository Structure

```
├── .github/
│   ├── dependabot.yml            # actions, pip, docker, terraform updates
│   └── workflows/
├── app/
│   ├── src/                      # Flask app (cart store: Redis or in-process)
│   ├── tests/
│   ├── gunicorn.conf.py          # workers, timeouts, JSON access logs, metrics
│   └── Dockerfile                # digest-pinned base, venv, non-root, no pip at runtime
├── helm/flask-store/             # chart + values-{dev,staging,prod}.yaml
├── terraform/
│   ├── env/{dev,staging,prod}.tfvars
│   ├── modules/
│   │   ├── vpc/                  # VPC, 3 public + 3 private subnets, NAT (single or per-AZ), flow logs
│   │   ├── eks/                  # cluster, node group, access entries, add-ons, control-plane logs
│   │   ├── iam/                  # IRSA roles: app, LB controller, cluster autoscaler
│   │   ├── addons/               # Helm: LB controller, metrics-server, cluster autoscaler
│   │   └── ecr/                  # repo, lifecycle, enhanced (Inspector) scanning
│   └── *.tf
└── scripts/
    ├── bootstrap-tf-backend.sh   # one-time state bucket setup (idempotent)
    └── update-kubeconfig.sh
```

## Quick Start

### 1. Bootstrap the state backend (once per account)

```bash
# Prerequisites: AWS CLI, Terraform >= 1.10, kubectl, Helm 3
./scripts/bootstrap-tf-backend.sh
```

### 2. Provision an environment

```bash
cd terraform/
terraform init                                                        # dev
# terraform init -backend-config="key=talatwo/prod/terraform.tfstate"  # staging/prod
terraform plan  -var-file=env/dev.tfvars
terraform apply -var-file=env/dev.tfvars
```

Or use **Actions → Infrastructure → Run workflow** and pick the environment + action.

> The dev stack owns account-wide resources (ECR repo, ECR scanning config), so apply dev first.

### 3. Configure GitHub

**Repository secrets**

| Secret | Value |
|--------|-------|
| `AWS_ROLE_ARN` | Default deploy role (used by nightly scans and as fallback) |
| `AWS_PLAN_ROLE_ARN` | *(optional, recommended)* read-only role used for `terraform plan` |
| `NVD_API_KEY` | *(optional)* speeds up the nightly OWASP Dependency Check |

**Repository variables**

| Variable | Value |
|----------|-------|
| `AWS_REGION` | default `us-east-1` |
| `ECR_REPOSITORY` | default `talatwo-flask-store` |
| `ENABLE_PROMOTION` | `true` once staging/prod clusters exist |

**Environments** `dev`, `staging`, `prod` (Settings → Environments). Add **required reviewers** (at least on staging/prod; on dev too if you want infra applies gated) and set per environment:

| Name | Kind | Value |
|------|------|-------|
| `AWS_ROLE_ARN` | secret | role for this environment (trust `repo:<org>/<repo>:environment:<env>`) |
| `EKS_CLUSTER_NAME` | var | default `talatwo-<env>` |
| `APP_IRSA_ROLE_ARN` | var | `terraform output app_irsa_role_arn` |
| `APP_URL` | var | *(optional)* public URL for smoke tests, e.g. `https://shop.example.com` |

**Branch protection** on `main` and `dev`: require PRs, the scan jobs and the Terraform plan to pass.

### 4. Push

```bash
git push origin dev
```

## Cost

Rough us-east-1 on-demand estimates (verify with the AWS Pricing Calculator):

| Environment | Profile | ~$/month |
|---|---|---|
| dev | Spot t3/t3a.medium ×2, 1 NAT, no Container Insights, api+authenticator logs, 30-day retention | ~$200–$230 |
| staging | On-demand t3.large ×2, 1 NAT, full logging | ~$290 |
| prod | On-demand m6i.large ×3 (up to 9), NAT per AZ, full logging, + Redis/WAF when added | ~$530–$570 |

Fixed costs dominate dev: EKS control plane ($73), NAT gateway (~$33), ALB (~$22), public IPv4 (~$15).
An S3 gateway endpoint (free) keeps ECR image-layer pulls off the NAT in every environment.

> **EKS extended support:** a Kubernetes version past EKS standard support bills the control plane at
> $0.60/hr (~$438/month) instead of $0.10/hr. Check with
> `aws eks describe-cluster-versions --query 'clusterVersions[?clusterVersion==\`1.37\`]'` and keep
> `eks_cluster_version` (and `cluster_autoscaler_image_tag`) on a standard-support version.

Version upgrades: EKS moves one minor version per apply. To upgrade an existing cluster, bump
`eks_cluster_version` one step at a time and set `cluster_autoscaler_image_tag` to the matching
`v1.<minor>.x` each time; managed add-on versions follow automatically.

The dev profile intentionally relaxes three Checkov controls that the CI gate enforces on the defaults
(used by staging/prod): CKV_AWS_37 (all control-plane log types), and CKV_AWS_338 ×2 (365-day log retention).

## Before go-live (prod checklist)

- [ ] Restrict `cluster_endpoint_public_access_cidrs` in `env/prod.tfvars` (or deploy from self-hosted runners in the VPC)
- [ ] Set `ingress.tls.certificateArn`, a real host and `ingress.wafv2AclArn` in `values-prod.yaml`
- [ ] Provision Redis (e.g. ElastiCache with TLS) and set `redis.existingSecret` — without it carts are per-pod and lost on restart
- [ ] Use separate, least-privilege GitHub Actions roles per environment
- [ ] Set `monthly_budget_usd` / `budget_alert_emails` and activate the `Environment` cost-allocation tag
- [ ] Once the vpc-cni add-on runs with its IRSA role, remove the `node_cni` policy attachment (see TODO in `modules/eks/main.tf`)

## AWS IAM Role

The pipeline uses OIDC — no long-lived credentials. All workflows assume **`talatwo-github-actions`**
(repo secret `AWS_ROLE_ARN`), a role shared with the `shehuj/talatwo` repo:

1. **Trust:** `token.actions.githubusercontent.com`, `sub` = `repo:shehuj/devSecOps-eks-pipeline:*`
   (and the ID-based form), alongside the `talatwo` repo's entries. Managed outside this repo.
2. **Permissions for this pipeline:** the customer-managed policy `talatwo-devsecops-eks-pipeline`,
   defined in [`iam/github-actions-policy.json.tpl`](iam/github-actions-policy.json.tpl). Apply changes with
   ```bash
   ./scripts/apply-github-actions-policy.sh --dry-run   # render, size-check, Access Analyzer
   ./scripts/apply-github-actions-policy.sh             # create/update + attach
   ```
   It is scoped to `talatwo-<env>-*` IAM roles/policies, `talatwo-*` EKS clusters and ECR repos,
   `Project=talatwo`-tagged KMS keys and EKS clusters, the project's log groups and budgets, and the
   `talatwo-pipeline-tfstate-f9c38dd3` bucket. It cannot modify `talatwo-github-actions` itself, attach arbitrary
   managed policies, or delete the state bucket.
3. EC2/VPC/ELB permissions come from the role's existing `talatwo-deployer` inline policy.

> Because the role is shared, this repo's workflows can use the `talatwo` project's permissions and
> vice versa. Split into per-repo (and per-environment) roles if that coupling becomes a problem.

## Local Development

```bash
cd app/
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt -r requirements-dev.txt

pytest                      # tests + coverage gate
python -m src.app           # http://127.0.0.1:5000/products

# or the production image
docker build -t flask-store app/
docker run --rm --read-only --tmpfs /tmp -p 5000:5000 flask-store
```

Endpoints: `/health` (liveness), `/ready` (readiness — checks Redis), `/metrics` (Prometheus), `/products`, `/products/<id>`, `/cart` (GET/POST, per-client via `cart_id` cookie).

## Accessing the Cluster

```bash
./scripts/update-kubeconfig.sh --env dev
kubectl get pods -n dev
```

## Teardown

1. **Actions → Cleanup — Undeploy & Destroy Infrastructure → Run workflow**
2. Pick the environment and type its cluster name (e.g. `talatwo-dev`) to confirm
3. Check **destroy backend** only for a full wipe — it refuses while any environment still has resources in state
4. Approve the environment gate

Destroying **dev** also drains the shared ECR repo — destroy staging/prod first if they still need their images.

## Security Controls

See [SECURITY.md](SECURITY.md) for the scan gate matrix and hardening details.
