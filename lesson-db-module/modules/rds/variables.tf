variable "name" {
  description = "Name prefix for the instance or cluster and for all related resources"
  type        = string
}

variable "use_aurora" {
  description = "true creates an Aurora cluster (writer plus readers), false creates a single RDS instance"
  type        = bool
  default     = false
}

variable "engine" {
  description = "Engine of a standard RDS instance: postgres, mysql or mariadb. Used when use_aurora = false"
  type        = string
  default     = "postgres"
}

variable "engine_version" {
  description = "Engine version of a standard RDS instance. List available ones with aws rds describe-db-engine-versions"
  type        = string
  default     = "17.12"
}

variable "parameter_group_family_rds" {
  description = "Parameter group family of a standard RDS instance. Must match engine and engine_version, for example postgres17"
  type        = string
  default     = "postgres17"
}

variable "engine_cluster" {
  description = "Aurora engine: aurora-postgresql or aurora-mysql. Used when use_aurora = true"
  type        = string
  default     = "aurora-postgresql"
}

variable "engine_version_cluster" {
  description = "Aurora engine version. Aurora versions differ from the original PostgreSQL releases"
  type        = string
  default     = "17.12"
}

variable "parameter_group_family_aurora" {
  description = "Parameter group family of Aurora. Must match engine_cluster and engine_version_cluster, for example aurora-postgresql17"
  type        = string
  default     = "aurora-postgresql17"
}

variable "aurora_replica_count" {
  description = "Number of Aurora reader instances in addition to the writer"
  type        = number
  default     = 1

  validation {
    condition     = var.aurora_replica_count >= 0
    error_message = "aurora_replica_count must be 0 or greater."
  }
}

variable "instance_class" {
  description = "Instance class of the RDS instance or of every Aurora instance. Aurora PostgreSQL needs db.t3.medium or larger"
  type        = string
  default     = "db.t3.medium"
}

variable "allocated_storage" {
  description = "Storage in GiB of a standard RDS instance. Ignored by Aurora, its storage grows automatically"
  type        = number
  default     = 20
}

variable "db_name" {
  description = "Name of the database created at start"
  type        = string
  default     = "appdb"
}

variable "username" {
  description = "Master username. Reserved words such as admin are not allowed by PostgreSQL"
  type        = string
  default     = "dbadmin"
}

variable "password" {
  description = "Master password, at least 8 characters. Pass it via TF_VAR_ variable of the root module, never commit it"
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.password) >= 8
    error_message = "password must be at least 8 characters long."
  }
}

variable "vpc_id" {
  description = "ID of the VPC where the database is placed"
  type        = string
}

variable "subnet_private_ids" {
  description = "Private subnet IDs, at least two in different availability zones. Used when publicly_accessible = false"
  type        = list(string)
}

variable "subnet_public_ids" {
  description = "Public subnet IDs, at least two in different availability zones. Used when publicly_accessible = true"
  type        = list(string)
  default     = []
}

variable "publicly_accessible" {
  description = "true makes the database reachable from the internet (public subnets), false keeps it inside the VPC"
  type        = bool
  default     = false
}

variable "multi_az" {
  description = "Standard RDS only: creates a standby in another availability zone. Aurora gets this from readers in other zones"
  type        = bool
  default     = false
}

variable "allowed_cidr_blocks" {
  description = "CIDR blocks allowed to connect to the database port. An empty list allows only the CIDR of the VPC"
  type        = list(string)
  default     = []
}

variable "backup_retention_period" {
  description = "Days to keep automatic backups, 0 disables them"
  type        = number
  default     = 7
}

variable "skip_final_snapshot" {
  description = "true deletes the database without a final snapshot. Keep true for training, set false in production"
  type        = bool
  default     = true
}

variable "deletion_protection" {
  description = "true blocks deletion of the database until it is switched off"
  type        = bool
  default     = false
}

variable "parameters" {
  description = "Instance-level parameters of the parameter group. Defaults are for PostgreSQL, override them for MySQL. work_mem is in kB"
  type        = map(string)
  default = {
    max_connections = "200"
    log_statement   = "ddl"
    work_mem        = "4096"
  }
}

variable "cluster_parameters" {
  description = "Aurora only: cluster-level parameters, for example rds.force_ssl"
  type        = map(string)
  default     = {}
}

variable "tags" {
  description = "Tags added to all resources of the module"
  type        = map(string)
  default     = {}
}
