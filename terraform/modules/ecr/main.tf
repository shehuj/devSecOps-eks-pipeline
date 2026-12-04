data "aws_caller_identity" "current" {}

# ── KMS key for ECR encryption (CKV2_AWS_64) ─────────────────────────────────

data "aws_iam_policy_document" "ecr_kms_policy" {
  # checkov:skip=CKV_AWS_109: KMS resource policies require resource=* — it refers to this key only, not all KMS keys
  # checkov:skip=CKV_AWS_111: KMS resource policies require resource=* — it refers to this key only, not all KMS keys
  # checkov:skip=CKV_AWS_356: KMS resource policies require resource=* — it refers to this key only, not all KMS keys
  statement {
    sid    = "EnableRootAccess"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
    actions   = ["kms:*"]
    resources = ["*"]
  }

  statement {
    sid    = "AllowECR"
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["ecr.amazonaws.com"]
    }
    actions = [
      "kms:GenerateDataKey*",
      "kms:Decrypt",
    ]
    resources = ["*"]
  }
}

resource "aws_kms_key" "ecr" {
  description             = "KMS key for ECR repository encryption"
  deletion_window_in_days = var.kms_deletion_window_days
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.ecr_kms_policy.json

  tags = {
    Name = "${var.project_name}-ecr-kms"
  }
}

resource "aws_kms_alias" "ecr" {
  name          = "alias/${var.project_name}-ecr"
  target_key_id = aws_kms_key.ecr.key_id
}

# ── ECR Repository ────────────────────────────────────────────────────────────

resource "aws_ecr_repository" "flask_store" {
  name                 = "${var.project_name}-flask-store"
  image_tag_mutability = "IMMUTABLE" # CKV_AWS_51 — SHA tags are unique per build

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "KMS"
    kms_key         = aws_kms_key.ecr.arn
  }

  tags = {
    Name = "${var.project_name}-flask-store"
  }
}

resource "aws_ecr_lifecycle_policy" "flask_store" {
  repository = aws_ecr_repository.flask_store.name

  # Images are tagged with the bare git SHA (no prefix), so match every tag.
  # Each release pushes 3 tags: <sha>, sha256-<digest>.sig (cosign signature) and
  # sha256-<digest>.att (SBOM attestation) — 90 tags ≈ the last 30 releases.
  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged images after 1 day"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 1
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep the 90 most recent tags (~30 releases incl. signatures/attestations)"
        selection = {
          tagStatus      = "tagged"
          tagPatternList = ["*"]
          countType      = "imageCountMoreThan"
          countNumber    = 90
        }
        action = { type = "expire" }
      }
    ]
  })
}

# Enhanced scanning (Amazon Inspector): continuous re-scans as new CVEs are published,
# covering OS and language packages. Registry-wide setting, scoped by the filter.
resource "aws_ecr_registry_scanning_configuration" "this" {
  scan_type = "ENHANCED"

  rule {
    scan_frequency = "CONTINUOUS_SCAN"
    repository_filter {
      filter      = "${var.project_name}-*"
      filter_type = "WILDCARD"
    }
  }
}
