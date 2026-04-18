package terraform.iam

# Example OPA/Conftest checks for Terraform plans. This complements Kyverno:
# Kyverno guards Kubernetes-managed IAM resources, while OPA guards Terraform
# before it reaches Terraform Cloud apply.

deny[msg] {
  resource := input.resource_changes[_]
  resource.type == "aws_iam_role_policy"
  policy := json.unmarshal(resource.change.after.policy)
  statement := policy.Statement[_]
  action := statement.Action
  action == "*"
  msg := sprintf("%s grants Action '*'", [resource.address])
}

deny[msg] {
  resource := input.resource_changes[_]
  resource.type == "aws_iam_role_policy"
  policy := json.unmarshal(resource.change.after.policy)
  statement := policy.Statement[_]
  action := statement.Action[_]
  action == "*"
  msg := sprintf("%s grants Action '*'", [resource.address])
}

deny[msg] {
  resource := input.resource_changes[_]
  resource.type == "aws_iam_role_policy"
  policy := json.unmarshal(resource.change.after.policy)
  statement := policy.Statement[_]
  statement.Resource == "*"
  not allowed_wildcard_resource(resource)
  msg := sprintf("%s grants Resource '*' without an approved exception", [resource.address])
}

deny[msg] {
  resource := input.resource_changes[_]
  resource.type == "aws_iam_role_policy"
  policy := json.unmarshal(resource.change.after.policy)
  statement := policy.Statement[_]
  resource_arn := statement.Resource[_]
  resource_arn == "*"
  not allowed_wildcard_resource(resource)
  msg := sprintf("%s grants Resource '*' without an approved exception", [resource.address])
}

allowed_wildcard_resource(resource) {
  resource.change.after.name == "approved-break-glass-policy"
}
