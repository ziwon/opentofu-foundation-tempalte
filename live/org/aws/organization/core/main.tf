module "stack" {
  source                    = "../../../../../stacks/aws/organization/core"
  context                   = { id = module.context.id, tags = module.context.tags }
  organizational_units      = var.organizational_units
  accounts                  = var.accounts
  identity_center_account   = var.identity_center_account
  additional_policy_types   = var.additional_policy_types
  service_access_principals = var.service_access_principals
}
