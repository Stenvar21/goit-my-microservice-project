variable "cluster_name" {
  description = "Name of the EKS cluster (used in IAM role names)"
  type        = string
}

variable "namespace" {
  description = "Kubernetes namespace for Jenkins"
  type        = string
  default     = "jenkins"
}

variable "chart_version" {
  description = "Version of the Jenkins Helm chart (check: helm search repo jenkins/jenkins)"
  type        = string
  default     = "5.15.11"
}

variable "oidc_provider_arn" {
  description = "ARN of the cluster's IAM OIDC provider (for IRSA)"
  type        = string
}

variable "oidc_provider_url" {
  description = "URL of the cluster's IAM OIDC provider (for IRSA)"
  type        = string
}

variable "ecr_repository_arn" {
  description = "ARN of the ECR repository Jenkins is allowed to push to"
  type        = string
}

variable "github_username" {
  description = "GitHub username used by Jenkins to read and push repositories"
  type        = string
  default     = "Stenvar21"
}

variable "github_token" {
  description = "GitHub fine-grained token (Contents: read/write). Pass via TF_VAR_github_token, never commit"
  type        = string
  sensitive   = true
}
