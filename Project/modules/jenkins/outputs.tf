output "jenkins_release_name" {
  description = "Name of the Jenkins Helm release"
  value       = helm_release.jenkins.name
}

output "jenkins_namespace" {
  description = "Namespace where Jenkins is installed"
  value       = helm_release.jenkins.namespace
}

output "jenkins_kaniko_role_arn" {
  description = "IAM role assumed by Jenkins agents (IRSA) to push to ECR"
  value       = aws_iam_role.jenkins_kaniko.arn
}

output "jenkins_url_command" {
  description = "Command that opens Jenkins on http://localhost:8080"
  value       = "kubectl port-forward svc/jenkins 8080:8080 -n ${helm_release.jenkins.namespace}"
}

output "jenkins_admin_password_command" {
  description = "Command to get the generated admin password (user: admin)"
  value       = "kubectl -n ${helm_release.jenkins.namespace} get secret jenkins -o jsonpath='{.data.jenkins-admin-password}' | base64 -d"
}
