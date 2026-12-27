output "argo_cd_release_name" {
  description = "Name of the Argo CD Helm release"
  value       = helm_release.argo_cd.name
}

output "argo_cd_namespace" {
  description = "Namespace where Argo CD is installed"
  value       = helm_release.argo_cd.namespace
}

output "argo_cd_url_command" {
  description = "Command that opens the Argo CD UI on https://localhost:8081"
  value       = "kubectl port-forward svc/argocd-server 8081:443 -n ${helm_release.argo_cd.namespace}"
}

output "argo_cd_admin_password_command" {
  description = "Command to get the initial admin password (user: admin)"
  value       = "kubectl -n ${helm_release.argo_cd.namespace} get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
}
