output "argo_cd_release_name" {
  description = "Name of the Argo CD Helm release"
  value       = helm_release.argo_cd.name
}

output "argo_cd_namespace" {
  description = "Namespace where Argo CD is installed"
  value       = helm_release.argo_cd.namespace
}

output "argo_cd_url_command" {
  description = "Command to get the Argo CD UI address (open it over https)"
  value       = "kubectl -n ${helm_release.argo_cd.namespace} get svc -l app.kubernetes.io/name=argocd-server -o jsonpath='{.items[0].status.loadBalancer.ingress[0].hostname}'"
}

output "argo_cd_admin_password_command" {
  description = "Command to get the initial admin password (user: admin)"
  value       = "kubectl -n ${helm_release.argo_cd.namespace} get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
}
