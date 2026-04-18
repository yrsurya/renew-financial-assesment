# Example usage of the per-service IRSA module.
#
# The maintenance burden is reduced to data entries, while each service keeps a
# separate role, trust policy subject, CloudTrail identity, and secret boundary.

locals {
  environment = "prod"
  namespace   = "services"
  region      = "us-east-2"
  account_id  = "123456789012"

  service_irsa = {
    payment_processor = {
      service_name         = "payment-processor"
      service_account_name = "payment-processor"
      ssm_parameter_path   = "/payment-processor"
      secret_name_prefix   = "payment-processor"
      kms_key_arns         = [module.service_secrets_kms.key_arn]
      event_bus_arns       = [module.platform_events.bus_arn]
      owner                = "payments-platform"
      business_criticality = "critical"
      data_classification  = "restricted"
    }

    notification_sender = {
      service_name         = "notification-sender"
      service_account_name = "notification-sender"
      ssm_parameter_path   = "/notification-sender"
      secret_name_prefix   = "notification-sender"
      kms_key_arns         = [module.service_secrets_kms.key_arn]
      event_bus_arns       = [module.platform_events.bus_arn]
      owner                = "customer-communications"
      business_criticality = "medium"
      data_classification  = "confidential"
    }
  }
}

module "service_irsa" {
  for_each = local.service_irsa

  source = "../section2-irsa-module"

  service_name         = each.value.service_name
  environment          = local.environment
  namespace            = local.namespace
  service_account_name = each.value.service_account_name

  region            = local.region
  account_id        = local.account_id
  oidc_provider_arn = data.terraform_remote_state.network.outputs.oidc_provider_arn
  oidc_provider_url = data.terraform_remote_state.network.outputs.oidc_provider_url

  ssm_parameter_path = each.value.ssm_parameter_path
  secret_name_prefix = each.value.secret_name_prefix
  kms_key_arns       = each.value.kms_key_arns
  event_bus_arns     = each.value.event_bus_arns

  owner                = each.value.owner
  business_criticality = each.value.business_criticality
  data_classification  = each.value.data_classification
}
