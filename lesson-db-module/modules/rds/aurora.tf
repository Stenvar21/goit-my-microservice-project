resource "aws_rds_cluster_parameter_group" "aurora" {
  count       = var.use_aurora ? 1 : 0
  name        = "${var.name}-aurora-cluster-params"
  family      = var.parameter_group_family_aurora
  description = "Aurora cluster parameter group for ${var.name}"

  dynamic "parameter" {
    for_each = var.cluster_parameters
    content {
      name         = parameter.key
      value        = parameter.value
      apply_method = "pending-reboot"
    }
  }

  tags = var.tags
}

# Unlike the lecture: max_connections, log_statement and work_mem are instance-level in Aurora,
# so they go to a DB parameter group, not to the cluster one
resource "aws_db_parameter_group" "aurora" {
  count       = var.use_aurora ? 1 : 0
  name        = "${var.name}-aurora-params"
  family      = var.parameter_group_family_aurora
  description = "Aurora instance parameter group for ${var.name}"

  dynamic "parameter" {
    for_each = var.parameters
    content {
      name         = parameter.key
      value        = parameter.value
      apply_method = "pending-reboot"
    }
  }

  tags = var.tags
}

resource "aws_rds_cluster" "aurora" {
  count                           = var.use_aurora ? 1 : 0
  cluster_identifier              = "${var.name}-cluster"
  engine                          = var.engine_cluster
  engine_version                  = var.engine_version_cluster
  master_username                 = var.username
  master_password                 = var.password
  database_name                   = var.db_name
  storage_encrypted               = true
  db_subnet_group_name            = aws_db_subnet_group.default.name
  vpc_security_group_ids          = [aws_security_group.rds.id]
  backup_retention_period         = var.backup_retention_period
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.aurora[0].name
  skip_final_snapshot             = var.skip_final_snapshot
  final_snapshot_identifier       = var.skip_final_snapshot ? null : "${var.name}-final-snapshot"
  deletion_protection             = var.deletion_protection

  tags = var.tags
}

resource "aws_rds_cluster_instance" "aurora_writer" {
  count                   = var.use_aurora ? 1 : 0
  identifier              = "${var.name}-writer"
  cluster_identifier      = aws_rds_cluster.aurora[0].id
  engine                  = var.engine_cluster
  engine_version          = var.engine_version_cluster
  instance_class          = var.instance_class
  db_subnet_group_name    = aws_db_subnet_group.default.name
  db_parameter_group_name = aws_db_parameter_group.aurora[0].name
  publicly_accessible     = var.publicly_accessible

  tags = var.tags
}

resource "aws_rds_cluster_instance" "aurora_readers" {
  count                   = var.use_aurora ? var.aurora_replica_count : 0
  identifier              = "${var.name}-reader-${count.index}"
  cluster_identifier      = aws_rds_cluster.aurora[0].id
  engine                  = var.engine_cluster
  engine_version          = var.engine_version_cluster
  instance_class          = var.instance_class
  db_subnet_group_name    = aws_db_subnet_group.default.name
  db_parameter_group_name = aws_db_parameter_group.aurora[0].name
  publicly_accessible     = var.publicly_accessible

  tags = var.tags

  depends_on = [aws_rds_cluster_instance.aurora_writer]
}
