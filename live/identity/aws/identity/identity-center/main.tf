module "stack" {
  source        = "../../../../../stacks/aws/identity/identity-center"
  context       = { id = module.context.id, tags = module.context.tags }
  accounts      = var.accounts
  create_groups = var.create_groups
  grants        = var.grants
}
