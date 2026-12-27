output "s3_bucket_name" {
  description = "Name of the S3 bucket for Terraform state"
  value       = module.s3_backend.s3_bucket_name
}

output "s3_bucket_url" {
  description = "URL of the S3 bucket for Terraform state"
  value       = module.s3_backend.s3_bucket_url
}

output "dynamodb_table_name" {
  description = "Name of the DynamoDB table for Terraform state locking"
  value       = module.s3_backend.dynamodb_table_name
}

output "vpc_id" {
  description = "ID of the created VPC"
  value       = module.vpc.vpc_id
}

output "public_subnets" {
  description = "List of public subnet IDs"
  value       = module.vpc.public_subnets
}

output "private_subnets" {
  description = "List of private subnet IDs"
  value       = module.vpc.private_subnets
}

output "internet_gateway_id" {
  description = "ID of the Internet Gateway"
  value       = module.vpc.internet_gateway_id
}

output "nat_gateway_id" {
  description = "ID of the NAT Gateway"
  value       = module.vpc.nat_gateway_id
}

output "ecr_repository_url" {
  description = "URL of the ECR repository"
  value       = module.ecr.repository_url
}

output "eks_cluster_name" {
  description = "Name of the EKS cluster"
  value       = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  description = "API server endpoint of the EKS cluster"
  value       = module.eks.cluster_endpoint
}

output "eks_cluster_arn" {
  description = "ARN of the EKS cluster"
  value       = module.eks.cluster_arn
}

output "eks_node_group_name" {
  description = "Name of the EKS managed node group"
  value       = module.eks.node_group_name
}

output "jenkins_namespace" {
  description = "Namespace where Jenkins is installed"
  value       = module.jenkins.jenkins_namespace
}

output "jenkins_url_command" {
  description = "Command that opens Jenkins on http://localhost:8080"
  value       = module.jenkins.jenkins_url_command
}

output "jenkins_admin_password_command" {
  description = "Command to get the generated Jenkins admin password (user: admin)"
  value       = module.jenkins.jenkins_admin_password_command
}

output "jenkins_kaniko_role_arn" {
  description = "IAM role assumed by Jenkins agents (IRSA) to push to ECR"
  value       = module.jenkins.jenkins_kaniko_role_arn
}

output "argo_cd_namespace" {
  description = "Namespace where Argo CD is installed"
  value       = module.argo_cd.argo_cd_namespace
}

output "argo_cd_url_command" {
  description = "Command that opens the Argo CD UI on https://localhost:8081"
  value       = module.argo_cd.argo_cd_url_command
}

output "argo_cd_admin_password_command" {
  description = "Command to get the initial Argo CD admin password (user: admin)"
  value       = module.argo_cd.argo_cd_admin_password_command
}

output "rds_endpoint" {
  description = "Address to connect to the database (instance address or Aurora writer endpoint)"
  value       = module.rds.endpoint
}

output "rds_reader_endpoint" {
  description = "Aurora reader endpoint, null for a standard RDS instance"
  value       = module.rds.reader_endpoint
}

output "rds_port" {
  description = "Port of the database"
  value       = module.rds.port
}

output "rds_security_group_id" {
  description = "ID of the security group of the database"
  value       = module.rds.security_group_id
}

output "rds_parameter_group_name" {
  description = "Name of the DB parameter group"
  value       = module.rds.parameter_group_name
}

output "monitoring_namespace" {
  description = "Namespace of Prometheus and Grafana"
  value       = module.monitoring.namespace
}

output "grafana_url_command" {
  description = "Command that opens Grafana on http://localhost:3000"
  value       = module.monitoring.grafana_url_command
}

output "grafana_admin_password_command" {
  description = "Command to get the Grafana password (user: admin)"
  value       = module.monitoring.grafana_admin_password_command
}

output "prometheus_url_command" {
  description = "Command that opens Prometheus on http://localhost:9090"
  value       = module.monitoring.prometheus_url_command
}
