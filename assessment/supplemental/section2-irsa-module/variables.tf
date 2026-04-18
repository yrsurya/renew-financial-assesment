variable "service_name" {
  description = "Service name used in IAM role names and secret paths."
  type        = string
}

variable "environment" {
  description = "Deployment environment, such as dev, uat, or prod."
  type        = string
}

variable "namespace" {
  description = "Kubernetes namespace containing the service account."
  type        = string
}

variable "service_account_name" {
  description = "Kubernetes service account allowed to assume this role."
  type        = string
}

variable "region" {
  description = "AWS region."
  type        = string
}

variable "account_id" {
  description = "AWS account ID."
  type        = string
}

variable "oidc_provider_arn" {
  description = "IAM OIDC provider ARN for the EKS cluster."
  type        = string
}

variable "oidc_provider_url" {
  description = "OIDC provider URL without the https:// prefix."
  type        = string
}

variable "ssm_parameter_path" {
  description = "Service-specific SSM parameter path, without leading slash wildcard normalization."
  type        = string
}

variable "secret_name_prefix" {
  description = "Service-specific Secrets Manager secret prefix."
  type        = string
}

variable "kms_key_arns" {
  description = "KMS keys this service can use to decrypt its own secrets."
  type        = list(string)
  default     = []
}

variable "event_bus_arns" {
  description = "EventBridge buses this service can publish to."
  type        = list(string)
  default     = []
}

variable "owner" {
  description = "Owning team or support group for this service identity."
  type        = string
}

variable "business_criticality" {
  description = "Business criticality classification, such as low, medium, high, or critical."
  type        = string
}

variable "data_classification" {
  description = "Data classification for the service, such as internal, confidential, or restricted."
  type        = string
}

variable "additional_tags" {
  description = "Extra organization-specific tags."
  type        = map(string)
  default     = {}
}
