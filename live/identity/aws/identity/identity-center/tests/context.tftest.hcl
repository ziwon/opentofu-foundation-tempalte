mock_provider "aws" {
  mock_data "aws_ssoadmin_instances" {
    defaults = { arns = ["arn:aws:sso:::instance/ssoins-0000000000000000"], identity_store_ids = ["d-0000000000"] }
  }
  mock_data "aws_identitystore_user" {
    defaults = { user_id = "cccccccc-0000-0000-0000-000000000000" }
  }
  mock_resource "aws_identitystore_group" {
    defaults = { group_id = "aaaaaaaa-0000-0000-0000-000000000000" }
  }
  mock_resource "aws_ssoadmin_permission_set" {
    defaults = { arn = "arn:aws:sso:::permissionSet/ssoins-0000000000000000/ps-0000000000000000" }
  }
}

run "deployment_context" {
  command = plan
  assert {
    condition     = module.context.id == "${var.namespace}-${var.name}-${var.environment}"
    error_message = "Resource identity must include the selected environment."
  }
  assert {
    condition     = module.context.tags == merge(var.tags, { project = var.namespace, environment = var.environment, managed_by = "iac" })
    error_message = "The selected deployment must receive standard and additional tags."
  }
}

run "additional_tags_keep_identity" {
  command = plan
  variables {
    tags = { owner = "platform", cost_center = "research" }
  }
  assert {
    condition     = module.context.id == "${var.namespace}-${var.name}-${var.environment}" && module.context.tags.owner == "platform" && module.context.tags.cost_center == "research"
    error_message = "Additional tags must be passed through without renaming resources."
  }
}

run "identity_account_is_isolated" {
  command = plan
  assert {
    condition = length(setintersection(
      [for item in output.assignments : item.principal if item.account == "identity"],
      [for item in output.assignments : item.principal if item.account != "identity"],
    )) == 0
    error_message = "The identity account controls access to every other account, so its administrators must be a separate group."
  }
}
