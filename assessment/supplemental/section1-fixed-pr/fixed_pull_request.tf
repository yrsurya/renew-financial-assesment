# Example correction for the Section 1 PR.
#
# This is not meant to be copy/pasted into production as-is; values such as
# account ID, OIDC provider, KMS key, and image tag would normally come from
# environment locals, remote state, or release pipeline inputs.

locals {
  service_name = "my-service"
  namespace    = "services"
  region       = "us-east-2"
  account_id   = "123456789012"

  oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/oidc.eks.us-east-2.amazonaws.com/id/EXAMPLE"
  oidc_provider_url = "oidc.eks.us-east-2.amazonaws.com/id/EXAMPLE"

  labels = {
    app = local.service_name
  }
}

resource "aws_iam_role" "service_role" {
  name = "${local.service_name}-prod-irsa"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = local.oidc_provider_arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${local.oidc_provider_url}:aud" = "sts.amazonaws.com"
          "${local.oidc_provider_url}:sub" = "system:serviceaccount:${local.namespace}:${local.service_name}"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "service_policy" {
  name = "${local.service_name}-prod-access"
  role = aws_iam_role.service_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadServiceParameters"
        Effect = "Allow"
        Action = [
          "ssm:GetParameter",
          "ssm:GetParameters",
          "ssm:GetParametersByPath"
        ]
        Resource = "arn:aws:ssm:${local.region}:${local.account_id}:parameter/${local.service_name}/*"
      },
      {
        Sid    = "ReadServiceSecrets"
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret"
        ]
        Resource = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:${local.service_name}/*"
      },
      {
        Sid    = "DecryptServiceSecrets"
        Effect = "Allow"
        Action = [
          "kms:Decrypt"
        ]
        Resource = "arn:aws:kms:${local.region}:${local.account_id}:key/replace-with-service-secrets-key-id"
        Condition = {
          StringEquals = {
            "kms:ViaService" = "secretsmanager.${local.region}.amazonaws.com"
          }
        }
      }
    ]
  })
}

resource "kubernetes_service_account" "app" {
  metadata {
    name      = local.service_name
    namespace = local.namespace

    annotations = {
      "eks.amazonaws.com/role-arn" = aws_iam_role.service_role.arn
    }

    labels = local.labels
  }
}

resource "kubernetes_deployment" "app" {
  metadata {
    name      = local.service_name
    namespace = local.namespace
    labels    = local.labels
  }

  spec {
    replicas = 3

    selector {
      match_labels = local.labels
    }

    strategy {
      type = "RollingUpdate"

      rolling_update {
        max_surge       = 1
        max_unavailable = 0
      }
    }

    template {
      metadata {
        labels = local.labels
      }

      spec {
        service_account_name = kubernetes_service_account.app.metadata[0].name

        container {
          name  = "app"
          image = "123456789012.dkr.ecr.us-east-2.amazonaws.com/my-service:2026-04-18-abcdef"

          port {
            name           = "http"
            container_port = 3000
          }

          env {
            name = "DATABASE_URL"
            value_from {
              secret_key_ref {
                name = "${local.service_name}-database"
                key  = "url"
              }
            }
          }

          env {
            name = "REDIS_URL"
            value_from {
              secret_key_ref {
                name = "${local.service_name}-redis"
                key  = "url"
              }
            }
          }

          resources {
            requests = {
              cpu    = "500m"
              memory = "1Gi"
            }
            limits = {
              cpu    = "1"
              memory = "2Gi"
            }
          }

          readiness_probe {
            http_get {
              path = "/up"
              port = "http"
            }
            initial_delay_seconds = 10
            period_seconds        = 10
            timeout_seconds       = 2
            failure_threshold     = 3
          }

          liveness_probe {
            http_get {
              path = "/up"
              port = "http"
            }
            initial_delay_seconds = 30
            period_seconds        = 20
            timeout_seconds       = 2
            failure_threshold     = 3
          }
        }
      }
    }
  }
}

