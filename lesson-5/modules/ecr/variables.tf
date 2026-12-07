variable "ecr_name" {
  description = "Name of the ECR repository"
  type        = string
}

variable "scan_on_push" {
  description = "Whether images are scanned for vulnerabilities after being pushed"
  type        = bool
  default     = true
}
