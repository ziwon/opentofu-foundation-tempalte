# The delegated administrator cannot manage permission sets of the management account,
# so this root owns them under their own names. It grants users only, because the
# delegated administrator can change the members of any group.
module "stack" {
  source                = "../../../../../stacks/aws/identity/identity-center"
  context               = { id = module.context.id, tags = module.context.tags }
  accounts              = { org = var.aws_account_id }
  permission_set_prefix = "Org"
  grants                = [for grant in var.grants : { persona = grant.persona, user = grant.user, accounts = ["org"] }]
}
