variable "name" {
  description = "Name of the Argo CD Helm release"
  type        = string
  default     = "argo-cd"
}

variable "namespace" {
  description = "Kubernetes namespace for Argo CD"
  type        = string
  default     = "argocd"
}

variable "chart_version" {
  description = "Version of the argo-cd Helm chart (check: helm search repo argo/argo-cd)"
  type        = string
  default     = "10.20.12"
}

variable "github_token" {
  description = "GitHub fine-grained token so Argo CD can read the chart repository. Pass via TF_VAR_github_token, never commit"
  type        = string
  sensitive   = true
}
