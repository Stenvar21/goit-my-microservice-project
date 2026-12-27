output "namespace" {
  description = "Namespace of the monitoring stack"
  value       = helm_release.prometheus.namespace
}

output "grafana_url_command" {
  description = "Command that opens Grafana on http://localhost:3000"
  value       = "kubectl port-forward svc/grafana 3000:80 -n ${helm_release.grafana.namespace}"
}

output "grafana_admin_password_command" {
  description = "Command to get the generated Grafana password (user: admin)"
  value       = "kubectl -n ${helm_release.grafana.namespace} get secret grafana -o jsonpath='{.data.admin-password}' | base64 -d"
}

output "prometheus_url_command" {
  description = "Command that opens Prometheus on http://localhost:9090"
  value       = "kubectl port-forward svc/prometheus-server 9090:80 -n ${helm_release.prometheus.namespace}"
}
