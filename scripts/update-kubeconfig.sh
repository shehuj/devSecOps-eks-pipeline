#!/usr/bin/env bash
# update-kubeconfig.sh
#
# Convenience wrapper to update local kubeconfig for an environment's EKS cluster.
# Requires: aws CLI, kubectl, and valid AWS credentials.
#
# Usage:
#   ./scripts/update-kubeconfig.sh                     # dev
#   ./scripts/update-kubeconfig.sh --env prod
#   ./scripts/update-kubeconfig.sh --env staging --region eu-west-1

set -euo pipefail

PROJECT="talatwo"
ENVIRONMENT="dev"
REGION="${AWS_REGION:-us-east-1}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env)    ENVIRONMENT="$2"; shift 2 ;;
    --region) REGION="$2"; shift 2 ;;
    *) echo "Unknown flag: $1"; exit 1 ;;
  esac
done

CLUSTER_NAME="${PROJECT}-${ENVIRONMENT}"

echo "==> Updating kubeconfig"
echo "    Cluster : $CLUSTER_NAME"
echo "    Region  : $REGION"

aws eks update-kubeconfig \
  --name "$CLUSTER_NAME" \
  --region "$REGION" \
  --alias "$CLUSTER_NAME"

echo ""
echo "==> Verifying cluster access"
kubectl get nodes
