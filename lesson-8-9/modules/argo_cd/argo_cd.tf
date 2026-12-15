# 1) Сам Argo CD: після цього в кластері з'являється тип ресурсу Application.
resource "helm_release" "argo_cd" {
  name       = var.name
  namespace  = var.namespace
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  version    = var.chart_version

  create_namespace = true
  timeout          = 600

  values = [file("${path.module}/values.yaml")]
}

# 2) Наш чарт зі списком Application і доступом до Git (папка charts/).
# Його власні значення беруться з charts/values.yaml, токен приходить окремо.
resource "helm_release" "argo_apps" {
  name             = "${var.name}-apps"
  chart            = "${path.module}/charts"
  namespace        = var.namespace
  create_namespace = false

  set_sensitive {
    name  = "githubToken"
    value = var.github_token
  }

  depends_on = [helm_release.argo_cd]
}
