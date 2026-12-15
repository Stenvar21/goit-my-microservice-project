# У модулі лише оголошуємо потрібні провайдери.
# Підключення до кластера (provider "helm") налаштоване в кореневому main.tf.
terraform {
  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.17"
    }
  }
}
