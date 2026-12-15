locals {
  oidc_issuer = replace(var.oidc_provider_url, "https://", "")
}

# Namespace створюємо ДО Helm-релізу: ServiceAccount і Secret мусять існувати,
# коли Jenkins стартує (інакше helm_release чекатиме Pod, якому нічого підключити).
resource "kubernetes_namespace_v1" "jenkins" {
  metadata {
    name = var.namespace
  }
}

# Клас сховища для диска Jenkins (gp3). Не робимо його default,
# бо в EKS уже є стандартний gp2, а два default-класи створюють плутанину.
resource "kubernetes_storage_class_v1" "ebs" {
  metadata {
    name = "ebs-sc"
  }

  storage_provisioner    = "ebs.csi.aws.com"
  reclaim_policy         = "Delete"
  volume_binding_mode    = "WaitForFirstConsumer"
  allow_volume_expansion = true

  parameters = {
    type = "gp3"
  }
}

# IRSA: роль для агентів (Kaniko), що пушать образи в ECR без жодних ключів.
resource "aws_iam_role" "jenkins_kaniko" {
  name = "${var.cluster_name}-jenkins-kaniko-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = var.oidc_provider_arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${local.oidc_issuer}:sub" = "system:serviceaccount:${var.namespace}:jenkins-sa"
          "${local.oidc_issuer}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "jenkins_ecr" {
  name = "${var.cluster_name}-jenkins-kaniko-ecr-policy"
  role = aws_iam_role.jenkins_kaniko.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # Токен для входу в ECR видається на весь акаунт, тому тут "*".
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        # Решта дій дозволена лише для нашого репозиторію.
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
          "ecr:DescribeRepositories"
        ]
        Resource = var.ecr_repository_arn
      }
    ]
  })
}

# ServiceAccount агентів: його ім'я вказуємо в Jenkinsfile (serviceAccountName: jenkins-sa).
resource "kubernetes_service_account_v1" "jenkins_agent" {
  metadata {
    name      = "jenkins-sa"
    namespace = kubernetes_namespace_v1.jenkins.metadata[0].name

    annotations = {
      "eks.amazonaws.com/role-arn" = aws_iam_role.jenkins_kaniko.arn
    }
  }
}

# Токен GitHub потрапляє в Jenkins через Secret, а не через Git.
# Ключі стають доступними в JCasC як ${github-credentials-username} і ${github-credentials-token}.
resource "kubernetes_secret_v1" "github" {
  metadata {
    name      = "github-credentials"
    namespace = kubernetes_namespace_v1.jenkins.metadata[0].name
  }

  data = {
    username = var.github_username
    token    = var.github_token
  }
}

resource "helm_release" "jenkins" {
  name       = "jenkins"
  namespace  = kubernetes_namespace_v1.jenkins.metadata[0].name
  repository = "https://charts.jenkins.io"
  chart      = "jenkins"
  version    = var.chart_version

  # Перший старт Jenkins ставить плагіни і може тривати довше за стандартні 5 хвилин.
  timeout = 900

  values = [file("${path.module}/values.yaml")]

  depends_on = [
    kubernetes_storage_class_v1.ebs,
    kubernetes_service_account_v1.jenkins_agent,
    kubernetes_secret_v1.github,
  ]
}
