data "aws_organizations_delegated_administrators" "identity" {
  service_principal = "sso.amazonaws.com"

  lifecycle {
    postcondition {
      condition     = contains([for admin in self.delegated_administrators : admin.id], var.aws_account_id)
      error_message = "Delegate IAM Identity Center to aws_account_id in org/aws/organization/core before assigning access."
    }
  }
}

data "aws_organizations_organization" "current" {
  lifecycle {
    postcondition {
      condition = alltrue([
        for key, id in var.accounts : [
          for member in self.non_master_accounts : member.id
          if member.state == "ACTIVE" && member.name == lookup(var.account_names, key, key)
        ] == [id]
      ])
      error_message = "Each accounts entry must match one active member by name and ID. Check the organization account_ids output and any account_names overrides."
    }
  }
}

module "stack" {
  source         = "../../../../../stacks/aws/identity/identity-center"
  context        = { id = module.context.id, tags = module.context.tags }
  accounts       = var.accounts
  managed_groups = var.managed_groups
  grants         = var.grants
  depends_on     = [data.aws_organizations_organization.current, data.aws_organizations_delegated_administrators.identity]
}
