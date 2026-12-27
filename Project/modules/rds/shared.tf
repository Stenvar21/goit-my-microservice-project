locals {
  engine     = var.use_aurora ? var.engine_cluster : var.engine
  port       = can(regex("mysql|mariadb", local.engine)) ? 3306 : 5432
  subnet_ids = var.publicly_accessible ? var.subnet_public_ids : var.subnet_private_ids
}

data "aws_vpc" "this" {
  id = var.vpc_id
}

resource "aws_db_subnet_group" "default" {
  name       = "${var.name}-subnet-group"
  subnet_ids = local.subnet_ids
  tags       = var.tags

  lifecycle {
    precondition {
      condition     = length(local.subnet_ids) >= 2
      error_message = "A DB subnet group needs subnets in at least two availability zones."
    }
  }
}

# Unlike the lecture: the port follows the engine and access is limited to the VPC, not 0.0.0.0/0
resource "aws_security_group" "rds" {
  name        = "${var.name}-sg"
  description = "Security group for ${var.name} database"
  vpc_id      = var.vpc_id

  ingress {
    from_port   = local.port
    to_port     = local.port
    protocol    = "tcp"
    cidr_blocks = length(var.allowed_cidr_blocks) > 0 ? var.allowed_cidr_blocks : [data.aws_vpc.this.cidr_block]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = var.tags
}
