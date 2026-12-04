# Cluster add-ons the app depends on:
#   - AWS Load Balancer Controller: turns the app's Ingress into an ALB
#   - metrics-server: CPU/memory metrics for the HorizontalPodAutoscaler
#   - Cluster Autoscaler: adds/removes nodes so HPA scale-outs can schedule
# Chart versions are pinned; bump deliberately (and the LBC IAM policy with it).

resource "helm_release" "aws_load_balancer_controller" {
  name       = "aws-load-balancer-controller"
  namespace  = "kube-system"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = "3.7.1" # matches modules/iam/policies/aws-load-balancer-controller.json (v3.7.1)

  atomic          = true
  cleanup_on_fail = true
  timeout         = 600

  values = [yamlencode({
    clusterName  = var.cluster_name
    region       = var.aws_region
    vpcId        = var.vpc_id
    replicaCount = 2
    serviceAccount = {
      create      = true
      name        = "aws-load-balancer-controller"
      annotations = { "eks.amazonaws.com/role-arn" = var.lb_controller_role_arn }
    }
    # Pod readiness gates are injected in namespaces labelled
    # elbv2.k8s.aws/pod-readiness-gate-inject=enabled (the deploy workflow does this)
    enableServiceMutatorWebhook = false
  })]
}

resource "helm_release" "metrics_server" {
  name       = "metrics-server"
  namespace  = "kube-system"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  version    = "3.14.0"

  atomic          = true
  cleanup_on_fail = true

  values = [yamlencode({
    replicas            = 2
    podDisruptionBudget = { enabled = true, minAvailable = 1 }
  })]
}

resource "helm_release" "cluster_autoscaler" {
  name       = "cluster-autoscaler"
  namespace  = "kube-system"
  repository = "https://kubernetes.github.io/autoscaler"
  chart      = "cluster-autoscaler"
  version    = "9.61.0"

  atomic          = true
  cleanup_on_fail = true

  values = [yamlencode({
    awsRegion     = var.aws_region
    autoDiscovery = { clusterName = var.cluster_name }
    # Autoscaler minor version must match the cluster's Kubernetes minor version
    image = { tag = var.cluster_autoscaler_image_tag }
    rbac = {
      serviceAccount = {
        create      = true
        name        = "cluster-autoscaler"
        annotations = { "eks.amazonaws.com/role-arn" = var.cluster_autoscaler_role_arn }
      }
    }
    extraArgs = {
      "balance-similar-node-groups"   = true
      "skip-nodes-with-system-pods"   = false
      "skip-nodes-with-local-storage" = false
      "expander"                      = "least-waste"
    }
  })]
}
