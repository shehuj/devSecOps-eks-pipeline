# Remote state: S3 bucket with S3-native state locking (Terraform >= 1.10).
# Run scripts/bootstrap-tf-backend.sh once before the first terraform init.
#
# `key` below is dev's state (kept at its original path so existing state is not
# orphaned). Other environments override it at init time:
#   terraform init -backend-config="key=talatwo/<env>/terraform.tfstate"
#
# dynamodb_table is kept only while migrating to use_lockfile — Terraform takes
# both locks when both are set. Remove it (and the table) once every runner and
# workstation is on Terraform >= 1.10.

terraform {
  backend "s3" {
    bucket         = "talatwo-pipeline-tfstate-f9c38dd3"
    key            = "talatwo/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    use_lockfile   = true
    dynamodb_table = "talatwo-pipeline-tflock"
  }
}
