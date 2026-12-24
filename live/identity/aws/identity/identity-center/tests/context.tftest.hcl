variables {
  aws_account_id = "111111111111"
  account_names  = {}
  accounts = {
    identity = "111111111111"
    shared   = "222222222222"
    dev      = "333333333333"
    stage    = "444444444444"
    prod     = "555555555555"
  }
}

mock_provider "aws" {
  mock_data "aws_organizations_delegated_administrators" {
    defaults = {
      delegated_administrators = [{
        id  = "111111111111", name = "identity", status = "ACTIVE"
        arn = "", email = "", delegation_enabled_date = "", joined_method = "", joined_timestamp = ""
      }]
    }
  }
  mock_data "aws_organizations_organization" {
    defaults = {
      non_master_accounts = [for name, id in {
        identity = "111111111111"
        shared   = "222222222222"
        dev      = "333333333333"
        stage    = "444444444444"
        prod     = "555555555555"
        } : {
        id  = id, name = name, state = "ACTIVE"
        arn = "", email = "", joined_method = "", joined_timestamp = "", status = "ACTIVE"
      }]
    }
  }
  mock_data "aws_ssoadmin_instances" {
    defaults = { arns = ["arn:aws:sso:::instance/ssoins-0000000000000000"], identity_store_ids = ["d-0000000000"] }
  }
  mock_data "aws_identitystore_user" {
    defaults = { user_id = "cccccccc-0000-0000-0000-000000000000" }
  }
  mock_data "aws_identitystore_group" {
    defaults = { group_id = "bbbbbbbb-0000-0000-0000-000000000000" }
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
      [for item in output.assignments : [item.type, item.principal] if item.account == "identity"],
      [for item in output.assignments : [item.type, item.principal] if item.account != "identity"],
    )) == 0
    error_message = "The identity account controls access to every other account, so its administrators must be a separate group."
  }
}

run "production_operators_are_separate" {
  command = plan
  assert {
    condition = length(setintersection(
      [for item in output.assignments : [item.type, item.principal] if item.account == "prod" && item.permission_set == "Operator"],
      [for item in output.assignments : [item.type, item.principal] if item.account != "prod" && item.permission_set == "Operator"],
    )) == 0
    error_message = "Production operators must be separate from operators in other accounts."
  }
  assert {
    condition = alltrue([
      for item in output.assignments : item.permission_set == "Viewer"
      if item.type == "GROUP" && item.principal == "aws-operators" && item.account == "prod"
    ])
    error_message = "General operators may only view prod."
  }
}

run "externally_managed_groups" {
  command = plan
  variables {
    managed_groups = []
    grants         = [{ persona = "viewer", group = "synced-viewers", accounts = ["dev"] }]
  }
  assert {
    condition     = one(output.assignments).principal == "synced-viewers"
    error_message = "A group synced from the identity provider must be able to receive a grant."
  }
}

run "identity_account_id_must_match" {
  command = plan
  variables {
    accounts = {
      identity = "222222222222"
      shared   = "111111111111"
      dev      = "333333333333"
      stage    = "444444444444"
      prod     = "555555555555"
    }
  }
  expect_failures = [var.accounts]
}

run "identity_group_cannot_also_operate_workloads" {
  command = plan
  variables {
    grants = [
      { persona = "operator", group = "aws-operators", accounts = ["identity"] },
      { persona = "operator", group = "aws-operators", accounts = ["dev"] },
    ]
  }
  expect_failures = [var.grants]
}

run "identity_cannot_share_one_grant_with_other_accounts" {
  command = plan
  variables {
    grants = [{ persona = "operator", group = "aws-operators", accounts = ["identity", "shared"] }]
  }
  expect_failures = [var.grants]
}

run "identity_user_cannot_also_operate_workloads" {
  command = plan
  variables {
    grants = [
      { persona = "operator", user = "operator@example.com", accounts = ["identity"] },
      { persona = "viewer", user = "operator@example.com", accounts = ["prod"] },
    ]
  }
  expect_failures = [var.grants]
}

run "swapped_workload_ids" {
  command = plan
  variables {
    accounts = {
      identity = "111111111111"
      shared   = "222222222222"
      dev      = "555555555555"
      stage    = "444444444444"
      prod     = "333333333333"
    }
  }
  expect_failures = [data.aws_organizations_organization.current]
}

run "missing_identity_center_delegation" {
  command = plan
  override_data {
    target = data.aws_organizations_delegated_administrators.identity
    values = { delegated_administrators = [] }
  }
  expect_failures = [data.aws_organizations_delegated_administrators.identity]
}

run "member_must_be_in_the_organization" {
  command = plan
  override_data {
    target = data.aws_organizations_organization.current
    values = { non_master_accounts = [] }
  }
  expect_failures = [data.aws_organizations_organization.current]
}

run "custom_member_name" {
  command = plan
  variables {
    accounts      = { identity = "111111111111", test = "333333333333" }
    account_names = { test = "dev" }
    grants        = [{ persona = "viewer", group = "aws-viewers", accounts = ["test"] }]
  }
}
