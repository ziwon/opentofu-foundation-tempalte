module "organization" {
  source                    = "../../../../modules/aws/organization"
  organizational_units      = var.organizational_units
  accounts                  = var.accounts
  additional_policy_types   = var.additional_policy_types
  service_access_principals = var.service_access_principals
  delegated_administrators  = { "sso.amazonaws.com" = var.identity_center_account }
  service_control_policies = {
    guardrails = {
      name                 = "${var.context.id}-guardrails"
      description          = "Baseline guardrails for every member account"
      content_json         = jsonencode(local.guardrails)
      organizational_units = toset([for path in var.organizational_units : path if !strcontains(path, "/")])
    }
  }
}
