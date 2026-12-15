# У модулі лише оголошуємо, які провайдери потрібні.
# Налаштування підключення до кластера (provider "helm" / "kubernetes") живуть у кореневому main.tf.
terraform {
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
