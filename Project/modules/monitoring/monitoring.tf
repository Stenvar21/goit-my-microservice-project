resource "helm_release" "prometheus" {
  name             = "prometheus"
  namespace        = var.namespace
  create_namespace = true
  repository       = "https://prometheus-community.github.io/helm-charts"
  chart            = "prometheus"
  version          = var.prometheus_chart_version
  timeout          = 600

  values = [file("${path.module}/prometheus-values.yaml")]
}

# The chart was moved to grafana-community, the old grafana.github.io repository is not updated
resource "helm_release" "grafana" {
  name       = "grafana"
  namespace  = var.namespace
  repository = "https://grafana-community.github.io/helm-charts"
  chart      = "grafana"
  version    = var.grafana_chart_version
  timeout    = 600

  values = [
    file("${path.module}/grafana-values.yaml"),
    yamlencode({
      dashboards = {
        default = {
          django-app = {
            json = file("${path.module}/dashboards/django-app.json")
          }
        }
      }
    }),
  ]

  depends_on = [helm_release.prometheus]
}
