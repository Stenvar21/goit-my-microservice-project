variable "namespace" {
  description = "Kubernetes namespace for Prometheus and Grafana"
  type        = string
  default     = "monitoring"
}

variable "prometheus_chart_version" {
  description = "Version of the prometheus-community/prometheus Helm chart"
  type        = string
  default     = "31.3.1"
}

variable "grafana_chart_version" {
  description = "Version of the grafana-community/grafana Helm chart"
  type        = string
  default     = "15.7.0"
}
