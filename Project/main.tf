terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.17"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.38"
    }
  }
}

provider "aws" {
  region = "us-west-2"
}

module "s3_backend" {
  source      = "./modules/s3-backend"
  bucket_name = "devops-training-bucket-071226"
  table_name  = "terraform-locks"
}

module "vpc" {
  source             = "./modules/vpc"
  vpc_cidr_block     = "10.0.0.0/16"
  public_subnets     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  private_subnets    = ["10.0.4.0/24", "10.0.5.0/24", "10.0.6.0/24"]
  availability_zones = ["us-west-2a", "us-west-2b", "us-west-2c"]
  vpc_name           = "final-project-vpc"
}

module "rds" {
  source = "./modules/rds"

  name       = "final-project-db"
  use_aurora = var.use_aurora

  # --- RDS only ---
  engine                     = "postgres"
  engine_version             = "17.12"
  parameter_group_family_rds = "postgres17"

  # --- Aurora only ---
  engine_cluster                = "aurora-postgresql"
  engine_version_cluster        = "17.12"
  parameter_group_family_aurora = "aurora-postgresql17"
  aurora_replica_count          = 1

  # --- Common ---
  # Aurora PostgreSQL has no micro class; the free plan allows only db.t3.micro for RDS
  instance_class          = var.use_aurora ? "db.t3.medium" : "db.t3.micro"
  allocated_storage       = 20
  db_name                 = "myapp"
  username                = "dbadmin"
  password                = var.db_password
  vpc_id                  = module.vpc.vpc_id
  subnet_private_ids      = module.vpc.private_subnets
  subnet_public_ids       = module.vpc.public_subnets
  publicly_accessible     = false
  multi_az                = false
  backup_retention_period = 1

  parameters = {
    max_connections = "200"
    log_statement   = "ddl"
    work_mem        = "4096"
  }

  tags = {
    Environment = "dev"
    Project     = "final-project"
  }
}

module "ecr" {
  source       = "./modules/ecr"
  ecr_name     = "final-project-ecr"
  scan_on_push = true
}

module "eks" {
  source             = "./modules/eks"
  cluster_name       = "final-project-eks"
  kubernetes_version = "1.36"
  subnet_ids         = module.vpc.private_subnets
  node_instance_type = "m7i-flex.large"
}

# depends_on відкладає читання до створення кластера (ім'я відоме вже на plan)
data "aws_eks_cluster" "eks" {
  name       = module.eks.cluster_name
  depends_on = [module.eks]
}

# Токен щоразу свіжий через AWS CLI (токен з data-source живе лише ~15 хв)
provider "helm" {
  kubernetes {
    host                   = data.aws_eks_cluster.eks.endpoint
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.eks.certificate_authority[0].data)

    exec {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", data.aws_eks_cluster.eks.name, "--region", "us-west-2"]
    }
  }
}

provider "kubernetes" {
  host                   = data.aws_eks_cluster.eks.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.eks.certificate_authority[0].data)

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", data.aws_eks_cluster.eks.name, "--region", "us-west-2"]
  }
}

module "metrics_server" {
  source = "./modules/metrics_server"

  depends_on = [module.eks]
}

# Connection data of the database for Django. The password never goes to Git, it lives only in Terraform state and in this Secret
resource "kubernetes_secret_v1" "django_db" {
  metadata {
    name      = "django-app-db"
    namespace = "default"
  }

  data = {
    POSTGRES_HOST     = module.rds.endpoint
    POSTGRES_PORT     = tostring(module.rds.port)
    POSTGRES_DB       = module.rds.db_name
    POSTGRES_USER     = module.rds.username
    POSTGRES_PASSWORD = var.db_password
  }

  depends_on = [module.eks]
}

module "jenkins" {
  source             = "./modules/jenkins"
  cluster_name       = module.eks.cluster_name
  oidc_provider_arn  = module.eks.oidc_provider_arn
  oidc_provider_url  = module.eks.oidc_provider_url
  ecr_repository_arn = module.ecr.repository_arn
  github_token       = var.github_token

  depends_on = [module.eks]
}

module "argo_cd" {
  source       = "./modules/argo_cd"
  github_token = var.github_token

  depends_on = [module.eks, kubernetes_secret_v1.django_db]
}

module "monitoring" {
  source = "./modules/monitoring"

  # Prometheus потрібен StorageClass ebs-sc, який створює модуль jenkins
  depends_on = [module.eks, module.jenkins]
}
