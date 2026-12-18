variable "github_token" {
  description = "GitHub fine-grained token (Contents: read/write on the app and chart repos). Pass via TF_VAR_github_token, never commit"
  type        = string
  sensitive   = true
}
