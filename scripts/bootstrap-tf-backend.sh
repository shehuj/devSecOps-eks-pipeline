#!/usr/bin/env bash
# bootstrap-tf-backend.sh
#
# Run ONCE per AWS account before the first `terraform init` to create the S3
# state bucket (and the legacy DynamoDB lock table, still referenced by
# terraform/backend.tf during the migration to S3-native locking).
# Safe to re-run: every step is idempotent and re-applies the hardening settings.
#
# Usage:
#   ./scripts/bootstrap-tf-backend.sh            # uses AWS_REGION or us-east-1

set -euo pipefail

BUCKET="talatwo-pipeline-tfstate-f9c38dd3"
TABLE="talatwo-pipeline-tflock"
REGION="${AWS_REGION:-us-east-1}"

echo "==> Bootstrapping Terraform backend"
echo "    Bucket : $BUCKET"
echo "    Table  : $TABLE"
echo "    Region : $REGION"
echo ""

# ── S3 Bucket ──────────────────────────────────────────────────────────────────
if aws s3api head-bucket --bucket "$BUCKET" 2>/dev/null; then
  echo "[SKIP] Bucket $BUCKET already exists — re-applying hardening"
else
  echo "[CREATE] S3 bucket: $BUCKET"
  if [ "$REGION" = "us-east-1" ]; then
    aws s3api create-bucket --bucket "$BUCKET" --region "$REGION"
  else
    aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
      --create-bucket-configuration "LocationConstraint=$REGION"
  fi
fi

aws s3api put-public-access-block \
  --bucket "$BUCKET" \
  --public-access-block-configuration \
    "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

# Versioning allows state recovery after a bad apply
aws s3api put-bucket-versioning \
  --bucket "$BUCKET" \
  --versioning-configuration Status=Enabled

aws s3api put-bucket-encryption \
  --bucket "$BUCKET" \
  --server-side-encryption-configuration '{
    "Rules": [{
      "ApplyServerSideEncryptionByDefault": { "SSEAlgorithm": "AES256" },
      "BucketKeyEnabled": true
    }]
  }'

# Keep 90 days of old state versions; clean up incomplete uploads
aws s3api put-bucket-lifecycle-configuration \
  --bucket "$BUCKET" \
  --lifecycle-configuration '{
    "Rules": [{
      "ID": "state-history",
      "Status": "Enabled",
      "Filter": {},
      "NoncurrentVersionExpiration": { "NoncurrentDays": 90, "NewerNoncurrentVersions": 20 },
      "AbortIncompleteMultipartUpload": { "DaysAfterInitiation": 7 }
    }]
  }'

# Deny any non-TLS access to state
aws s3api put-bucket-policy \
  --bucket "$BUCKET" \
  --policy "{
    \"Version\": \"2012-10-17\",
    \"Statement\": [{
      \"Sid\": \"DenyInsecureTransport\",
      \"Effect\": \"Deny\",
      \"Principal\": \"*\",
      \"Action\": \"s3:*\",
      \"Resource\": [\"arn:aws:s3:::$BUCKET\", \"arn:aws:s3:::$BUCKET/*\"],
      \"Condition\": { \"Bool\": { \"aws:SecureTransport\": \"false\" } }
    }]
  }"

echo "[OK] Bucket $BUCKET hardened"

# ── DynamoDB Lock Table (legacy — remove after S3-native locking migration) ──
if aws dynamodb describe-table --table-name "$TABLE" --region "$REGION" >/dev/null 2>&1; then
  echo "[SKIP] DynamoDB table $TABLE already exists"
else
  echo "[CREATE] DynamoDB table: $TABLE"
  aws dynamodb create-table \
    --table-name "$TABLE" \
    --attribute-definitions AttributeName=LockID,AttributeType=S \
    --key-schema AttributeName=LockID,KeyType=HASH \
    --billing-mode PAY_PER_REQUEST \
    --region "$REGION"

  echo "[WAIT] Waiting for table to become active..."
  aws dynamodb wait table-exists --table-name "$TABLE" --region "$REGION"
  echo "[OK] DynamoDB table $TABLE ready"
fi

echo ""
echo "==> Bootstrap complete. Next steps:"
echo "    1. cd terraform && terraform init                       # dev"
echo "       terraform init -backend-config=key=talatwo/<env>/terraform.tfstate   # staging/prod"
echo "    2. terraform apply -var-file=env/<env>.tfvars"
echo "    3. In GitHub → Settings → Environments → <env>, set:"
echo "         secret AWS_ROLE_ARN = output github_actions_role_arn"
echo "         var    EKS_CLUSTER_NAME, AWS_REGION, APP_IRSA_ROLE_ARN (output app_irsa_role_arn)"
echo "    4. In GitHub → Settings → Variables (repository), set ECR_REPOSITORY = talatwo-flask-store"
