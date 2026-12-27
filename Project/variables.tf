variable "github_token" {
  description = "GitHub fine-grained token: Contents read and write on the chart repo goit-django-chart, read on the app repo goit-my-microservice-project. Pass via TF_VAR_github_token, never commit"
  type        = string
  sensitive   = true
}

variable "db_password" {
  description = "Master password of the database. Pass via TF_VAR_db_password, never commit"
  type        = string
  sensitive   = true
}

variable "use_aurora" {
  description = "true creates an Aurora cluster, false creates a standard RDS instance. Switch with -var use_aurora=true"
  type        = bool
  default     = false
}
