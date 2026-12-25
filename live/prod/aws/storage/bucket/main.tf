module "stack" {
  source           = "../../../../../stacks/aws/storage/bucket"
  context          = { id = module.context.id, tags = module.context.tags }
  aws_account_id   = var.aws_account_id
  tag_based_access = var.tag_based_access
}
