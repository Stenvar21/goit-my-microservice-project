output "endpoint" {
  description = "Address to connect to: the instance address, or the writer endpoint of the Aurora cluster"
  value       = one(concat(aws_db_instance.standard[*].address, aws_rds_cluster.aurora[*].endpoint))
}

output "reader_endpoint" {
  description = "Load-balanced endpoint of the Aurora readers, null for a standard RDS instance"
  value       = one(aws_rds_cluster.aurora[*].reader_endpoint)
}

output "port" {
  description = "Port of the database"
  value       = local.port
}

output "db_name" {
  description = "Name of the database created at start"
  value       = var.db_name
}

output "username" {
  description = "Master username"
  value       = var.username
}

output "security_group_id" {
  description = "ID of the security group of the database"
  value       = aws_security_group.rds.id
}

output "subnet_group_name" {
  description = "Name of the DB subnet group"
  value       = aws_db_subnet_group.default.name
}

output "parameter_group_name" {
  description = "Name of the DB parameter group"
  value       = one(concat(aws_db_parameter_group.standard[*].name, aws_db_parameter_group.aurora[*].name))
}
