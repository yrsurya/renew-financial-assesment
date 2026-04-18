locals {
  role_name = "${var.service_name}-${var.environment}-irsa"

  tags = merge(
    {
      Service             = var.service_name
      Environment         = var.environment
      Owner               = var.owner
      BusinessCriticality = var.business_criticality
      DataClassification  = var.data_classification
      IdentityType        = "irsa"
      ManagedBy           = "terraform"
    },
    var.additional_tags
  )
}

resource "aws_iam_role" "this" {
  name = local.role_name
  tags = local.tags

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = var.oidc_provider_arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${var.oidc_provider_url}:aud" = "sts.amazonaws.com"
          "${var.oidc_provider_url}:sub" = "system:serviceaccount:${var.namespace}:${var.service_account_name}"
        }
      }
    }]
  })
}

data "aws_iam_policy_document" "this" {
  statement {
    sid    = "ReadOwnParameters"
    effect = "Allow"

    actions = [
      "ssm:GetParameter",
      "ssm:GetParameters",
      "ssm:GetParametersByPath"
    ]

    resources = [
      "arn:aws:ssm:${var.region}:${var.account_id}:parameter/${trimprefix(var.ssm_parameter_path, "/")}/*"
    ]
  }

  statement {
    sid    = "ReadOwnSecrets"
    effect = "Allow"

    actions = [
      "secretsmanager:DescribeSecret",
      "secretsmanager:GetSecretValue"
    ]

    resources = [
      "arn:aws:secretsmanager:${var.region}:${var.account_id}:secret:${var.secret_name_prefix}/*"
    ]
  }

  dynamic "statement" {
    for_each = length(var.kms_key_arns) > 0 ? [1] : []

    content {
      sid    = "DecryptOwnSecrets"
      effect = "Allow"

      actions = [
        "kms:Decrypt"
      ]

      resources = var.kms_key_arns
    }
  }

  dynamic "statement" {
    for_each = length(var.event_bus_arns) > 0 ? [1] : []

    content {
      sid    = "PublishServiceEvents"
      effect = "Allow"

      actions = [
        "events:PutEvents"
      ]

      resources = var.event_bus_arns
    }
  }
}

resource "aws_iam_role_policy" "this" {
  name   = "${var.service_name}-${var.environment}-access"
  role   = aws_iam_role.this.id
  policy = data.aws_iam_policy_document.this.json
}
