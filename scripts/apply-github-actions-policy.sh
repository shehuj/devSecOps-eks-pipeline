#!/usr/bin/env bash
# apply-github-actions-policy.sh
#
# Creates/updates the customer-managed policy that gives the GitHub Actions role
# (talatwo-github-actions, shared with the talatwo repo) what this pipeline needs:
# ECR push/pull, EKS deploys, and the Terraform-managed infrastructure — all scoped
# to talatwo-* names, project-tagged KMS keys and this repo's state bucket.
#
# The policy source is iam/github-actions-policy.json.tpl. The role's trust policy
# and its other policies are not touched.
#
# Usage:
#   ./scripts/apply-github-actions-policy.sh            # uses AWS_REGION or us-east-1
#   ./scripts/apply-github-actions-policy.sh --dry-run  # render + validate only

set -euo pipefail

ROLE_NAME="talatwo-github-actions"
POLICY_NAME="talatwo-devsecops-eks-pipeline"
REGION="${AWS_REGION:-us-east-1}"
DRY_RUN=false
[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=true

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TEMPLATE="$REPO_ROOT/iam/github-actions-policy.json.tpl"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
POLICY_ARN="arn:aws:iam::${ACCOUNT_ID}:policy/${POLICY_NAME}"

RENDERED="$(mktemp)"
trap 'rm -f "$RENDERED"' EXIT
sed -e "s/\${ACCOUNT_ID}/${ACCOUNT_ID}/g" -e "s/\${REGION}/${REGION}/g" "$TEMPLATE" \
  | jq -c . > "$RENDERED"

SIZE=$(wc -c < "$RENDERED" | tr -d ' ')
echo "==> Rendered policy: ${SIZE} chars (managed policy limit 6144)"
[ "$SIZE" -le 6144 ] || { echo "Policy too large"; exit 1; }

echo "==> IAM Access Analyzer validation"
FINDINGS=$(aws accessanalyzer validate-policy --policy-type IDENTITY_POLICY \
  --policy-document "file://$RENDERED" \
  --query 'findings[?findingType==`ERROR` || findingType==`SECURITY_WARNING`].[findingType,issueCode,findingDetails]' \
  --output text)
if [ -n "$FINDINGS" ]; then
  echo "$FINDINGS"; echo "Validation found errors/security warnings — aborting"; exit 1
fi
echo "    no errors or security warnings"

$DRY_RUN && { echo "==> Dry run — not applied"; exit 0; }

if aws iam get-policy --policy-arn "$POLICY_ARN" >/dev/null 2>&1; then
  # Managed policies keep at most 5 versions — drop the oldest non-default first
  VERSIONS=$(aws iam list-policy-versions --policy-arn "$POLICY_ARN" \
    --query 'Versions[?!IsDefaultVersion].VersionId' --output text)
  if [ "$(echo "$VERSIONS" | wc -w)" -ge 4 ]; then
    OLDEST=$(aws iam list-policy-versions --policy-arn "$POLICY_ARN" \
      --query 'sort_by(Versions[?!IsDefaultVersion], &CreateDate)[0].VersionId' --output text)
    aws iam delete-policy-version --policy-arn "$POLICY_ARN" --version-id "$OLDEST"
  fi
  aws iam create-policy-version --policy-arn "$POLICY_ARN" \
    --policy-document "file://$RENDERED" --set-as-default >/dev/null
  echo "==> Updated $POLICY_NAME (new default version)"
else
  aws iam create-policy --policy-name "$POLICY_NAME" \
    --description "devSecOps-eks-pipeline: ECR, EKS and Terraform-managed infra (talatwo-* scoped)" \
    --policy-document "file://$RENDERED" \
    --tags Key=Project,Value=talatwo Key=Repo,Value=devSecOps-eks-pipeline >/dev/null
  echo "==> Created $POLICY_NAME"
fi

aws iam attach-role-policy --role-name "$ROLE_NAME" --policy-arn "$POLICY_ARN"
echo "==> Attached to $ROLE_NAME"
