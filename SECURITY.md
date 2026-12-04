# Security Controls

## Scan Gates — workflow-app.yml

Every push and PR must pass all scan jobs before an image is built. PRs never push images.

| Job | Tool | Blocks? | Report |
|-----|------|---------|--------|
| `secret-scan` | TruffleHog (`--only-verified`) | Yes — any verified secret in new commits | Job log |
| `sast` | Bandit | Yes — MEDIUM+ severity and confidence | `bandit-report-<sha>` artifact |
| `sca` | pip-audit (`--strict`) | Yes — any known vulnerability in runtime deps | `pip-audit-report-<sha>` artifact |
| `iac-scan` | Hadolint | Yes — warnings and errors | Job log |
| `iac-scan` | `helm lint --strict` + render (dev/staging/prod) | Yes | Job log |
| `iac-scan` | Checkov (Helm + Dockerfile) | Yes — any failed check not in `.checkov.yaml` | Security tab (SARIF) |
| `iac-scan` | Trivy config | No — advisory | Security tab (SARIF) |
| `unit-tests` | pytest + coverage | Yes — failures or coverage < 85% | `coverage-<sha>` artifact |
| `build-and-push` | Trivy image | Yes — fixable CRITICAL/HIGH CVEs, before push | Job log + Security tab (SARIF) |
| `build-and-push` | Trivy SBOM (CycloneDX) | — | `sbom-<sha>` artifact (90d) + cosign attestation in ECR |
| `build-and-push` | cosign keyless signing | — | Signature in ECR, entry in public Rekor log |
| deploy | `cosign verify` | Yes — image must be signed by this repo's app workflow on `main`/`dev` | Job log |

## Infrastructure Scan Gates — workflow-infra.yml

| Tool | Blocks? |
|------|---------|
| Checkov (Terraform) | Yes |
| Trivy config (Terraform) | No — advisory, SARIF |
| `terraform fmt -check` / `validate` | Yes |
| Plan review | PR comment; apply runs the saved plan behind the environment's required reviewers |

## Suppressions

- **CVEs**: `app/.trivyignore` — each entry needs the CVE ID, why it's not exploitable here, and an expiry date.
- **Checkov**: `.checkov.yaml` (global, with justification) or inline `checkov:skip` comments.

## Infrastructure Security

| Control | Implementation |
|---------|---------------|
| No long-lived AWS credentials | GitHub OIDC (`id-token: write` + `role-to-assume`) |
| Least-privilege workflow tokens | `permissions: {}` at workflow level, granted per job |
| Pinned CI dependencies | Every action pinned to a commit SHA; Dependabot for actions, pip, Docker, Terraform |
| Reproducible infra | `.terraform.lock.hcl` committed; `init -lockfile=readonly` in CI |
| State | S3, versioned, encrypted, TLS-only bucket policy, S3-native locking |
| EKS API access | Access entries (`API_AND_CONFIG_MAP`); public endpoint CIDRs configurable per env |
| Secrets encryption | KMS envelope encryption for Kubernetes secrets (key rotation on, 30-day deletion window) |
| Control-plane logs | All log types, KMS-encrypted log group with 365-day retention |
| Workload identity | IRSA roles scoped to one namespace/service account each (app, vpc-cni, LB controller, autoscaler, CloudWatch agent) |
| Network policy | Enforced by the VPC CNI network policy agent; app accepts VPC traffic on :5000 only; egress limited to DNS, 443, 6379 |
| Image registry | IMMUTABLE tags, KMS encryption, Inspector enhanced continuous scanning, lifecycle expiry |
| Nodes | Private subnets only; AL2023 |
| Network logging | VPC flow logs to KMS-encrypted CloudWatch (365 days) |
| Ingress | ALB; TLS (ACM, TLS 1.3 policy, HTTP→HTTPS redirect) and WAFv2 via Helm values |

## Workload Security (Helm)

| Control | Setting |
|---------|---------|
| Non-root | `runAsNonRoot: true`, UID/GID 10001 |
| Read-only root filesystem | `readOnlyRootFilesystem: true`, size-limited emptyDir at `/tmp` |
| No privilege escalation | `allowPrivilegeEscalation: false`, `capabilities.drop: [ALL]`, seccomp `RuntimeDefault` |
| No Kubernetes API token | `automountServiceAccountToken: false` |
| Immutable image reference | Deployed by digest |
| HTTP hardening | `nosniff`, `X-Frame-Options: DENY`, CSP, HSTS, `no-store`; HttpOnly/SameSite cart cookie (`Secure` in prod) |
| Input validation | Strict type/range checks on cart input; JSON errors without stack traces |

## Nightly Scans — workflow-security.yml

Runs at 02:00 UTC daily. Results appear in the GitHub Security tab.

- **Gitleaks**: full git history scan for leaked secrets.
- **pip-audit**: catches CVEs published since the last build.
- **OWASP Dependency Check**: NVD cross-reference. Set `NVD_API_KEY` to avoid rate limits.
- **Trivy ECR**: the most recently pushed image, including unfixed CVEs.
- **Checkov full**: Terraform, Helm, Dockerfile and GitHub Actions.
