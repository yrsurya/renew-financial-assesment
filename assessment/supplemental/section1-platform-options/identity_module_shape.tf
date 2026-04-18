# Sketch of an opinionated module interface that can create either IRSA or
# EKS Pod Identity wiring from the same service-level input.

variable "service_identities" {
  description = "Service identity catalog. Platform defaults create baseline permissions; teams add narrow extras."
  type = map(object({
    namespace             = string
    service_account       = string
    identity_mode         = string # "pod_identity" or "irsa"
    ssm_path              = string
    secrets_prefix        = string
    kms_key_arns          = list(string)
    event_bus_arns        = list(string)
    additional_statements = optional(list(any), [])
  }))
}

locals {
  baseline_actions = {
    ssm = [
      "ssm:GetParameter",
      "ssm:GetParameters",
      "ssm:GetParametersByPath"
    ]
    secretsmanager = [
      "secretsmanager:DescribeSecret",
      "secretsmanager:GetSecretValue"
    ]
    kms = [
      "kms:Decrypt"
    ]
    events = [
      "events:PutEvents"
    ]
  }
}

# In the real module:
#
# - identity_mode = "pod_identity" creates:
#   - aws_iam_role with pods.eks.amazonaws.com trust
#   - aws_eks_pod_identity_association
#
# - identity_mode = "irsa" creates:
#   - aws_iam_role with cluster OIDC trust
#   - kubernetes_service_account annotation eks.amazonaws.com/role-arn
#
# Both modes share the same generated least-privilege policy document. That
# keeps the service boundary intact while allowing the platform team to migrate
# services from IRSA to Pod Identity service-by-service.

