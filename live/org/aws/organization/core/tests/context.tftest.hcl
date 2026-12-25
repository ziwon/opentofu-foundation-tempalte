mock_provider "aws" {
  mock_data "aws_organizations_organization" {
    defaults = {
      enabled_policy_types          = ["SERVICE_CONTROL_POLICY"]
      aws_service_access_principals = ["sso.amazonaws.com"]
    }
  }
  mock_resource "aws_organizations_organization" {
    defaults = { roots = [{ id = "r-0000", arn = "arn:aws:organizations::000000000000:root/o-fixture/r-0000", name = "Root", policy_types = [] }] }
  }
  mock_resource "aws_organizations_organizational_unit" {
    defaults = { id = "ou-0000-00000000" }
  }
  mock_resource "aws_organizations_account" {
    defaults = { id = "111111111111" }
  }
  mock_resource "aws_organizations_policy" {
    defaults = { id = "p-00000000" }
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

run "retain_existing_organization_settings" {
  command = plan
  override_data {
    target = module.stack.module.organization.data.aws_organizations_organization.current
    values = {
      enabled_policy_types          = ["SERVICE_CONTROL_POLICY", "TAG_POLICY"]
      aws_service_access_principals = ["sso.amazonaws.com", "guardduty.amazonaws.com"]
    }
  }
  variables {
    additional_policy_types   = ["TAG_POLICY"]
    service_access_principals = ["guardduty.amazonaws.com"]
  }
}

run "account_layout" {
  command = plan
  assert {
    condition     = alltrue([for environment in ["identity", "dev", "stage", "prod"] : contains(keys(output.account_ids), environment)])
    error_message = "Every environment under live/ needs its own member account."
  }
  assert {
    condition     = !contains(keys(output.account_ids), "org")
    error_message = "The management account exists before the organization and must not be vended."
  }
  assert {
    condition     = var.accounts["prod"].organizational_unit != var.accounts["dev"].organizational_unit
    error_message = "Production must sit in its own organizational unit so it can get stricter policies."
  }
}
