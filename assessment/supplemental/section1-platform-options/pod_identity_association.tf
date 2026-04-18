# Future option for Section 1: use EKS Pod Identity instead of IRSA.
#
# Pod Identity still keeps the per-service IAM boundary, but the role trust
# policy is reusable across clusters because it trusts pods.eks.amazonaws.com
# instead of a cluster-specific OIDC provider.

locals {
  service_name = "my-service"
  namespace    = "services"
  cluster_name = "shared-services-prod"
  region       = "us-east-2"
  account_id   = "123456789012"
}

resource "aws_iam_role" "pod_identity_role" {
  name = "${local.service_name}-prod-pod-identity"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "pods.eks.amazonaws.com"
      }
      Action = [
        "sts:AssumeRole",
        "sts:TagSession"
      ]
    }]
  })
}

resource "aws_iam_role_policy" "pod_identity_policy" {
  name = "${local.service_name}-prod-access"
  role = aws_iam_role.pod_identity_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadOwnParameters"
        Effect = "Allow"
        Action = [
          "ssm:GetParameter",
          "ssm:GetParameters",
          "ssm:GetParametersByPath"
        ]
        Resource = "arn:aws:ssm:${local.region}:${local.account_id}:parameter/${local.service_name}/*"
      },
      {
        Sid    = "ReadOwnSecrets"
        Effect = "Allow"
        Action = [
          "secretsmanager:DescribeSecret",
          "secretsmanager:GetSecretValue"
        ]
        Resource = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:${local.service_name}/*"
      },
      {
        Sid      = "DecryptOwnSecrets"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = "arn:aws:kms:${local.region}:${local.account_id}:key/replace-with-service-secrets-key-id"
      },
      {
        Sid      = "PublishServiceEvents"
        Effect   = "Allow"
        Action   = ["events:PutEvents"]
        Resource = "arn:aws:events:${local.region}:${local.account_id}:event-bus/platform-events"
      }
    ]
  })
}

resource "aws_eks_pod_identity_association" "app" {
  cluster_name    = local.cluster_name
  namespace       = local.namespace
  service_account = local.service_name
  role_arn        = aws_iam_role.pod_identity_role.arn
}

