variables {
  organizational_units = ["Infrastructure", "Workloads", "Workloads/Prod"]
  accounts = {
    identity = { email = "aws+identity@example.com", organizational_unit = "Infrastructure" }
    prod     = { email = "aws+prod@example.com", organizational_unit = "Workloads/Prod", name = "production" }
  }
  delegated_administrators = { "sso.amazonaws.com" = "identity" }
  service_control_policies = {
    guardrails = {
      name                 = "starter-guardrails"
      description          = "Fixture"
      content_json         = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Deny\",\"Action\":\"organizations:LeaveOrganization\",\"Resource\":\"*\"}]}"
      organizational_units = ["Infrastructure", "Workloads"]
    }
  }
}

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
  mock_resource "aws_organizations_account" {
    defaults = { id = "111111111111" }
  }
  mock_resource "aws_organizations_policy" {
    defaults = { id = "p-00000000" }
  }
}

override_resource {
  target = aws_organizations_organizational_unit.parent
  values = { id = "ou-0000-parent00" }
}

override_resource {
  target = aws_organizations_organizational_unit.nested
  values = { id = "ou-0000-nested00" }
}

run "organization_features" {
  command = plan
  assert {
    condition     = aws_organizations_organization.this.feature_set == "ALL" && aws_organizations_organization.this.enabled_policy_types == toset(["SERVICE_CONTROL_POLICY"])
    error_message = "The organization must enable all features and service control policies."
  }
  assert {
    condition     = aws_organizations_organization.this.aws_service_access_principals == toset(["iam.amazonaws.com", "sso.amazonaws.com"])
    error_message = "IAM and every delegated service need trusted access."
  }
  assert {
    condition     = aws_iam_organizations_features.root_access.enabled_features == toset(["RootCredentialsManagement", "RootSessions"])
    error_message = "Root access to member accounts must be centralized."
  }
}

run "retain_and_add_organization_features" {
  command = plan
  override_data {
    target = data.aws_organizations_organization.current
    values = {
      enabled_policy_types          = ["SERVICE_CONTROL_POLICY", "TAG_POLICY"]
      aws_service_access_principals = ["iam.amazonaws.com", "sso.amazonaws.com", "guardduty.amazonaws.com"]
    }
  }
  variables {
    additional_policy_types   = ["TAG_POLICY", "BACKUP_POLICY"]
    service_access_principals = ["guardduty.amazonaws.com", "backup.amazonaws.com"]
  }
  assert {
    condition     = aws_organizations_organization.this.enabled_policy_types == toset(["SERVICE_CONTROL_POLICY", "TAG_POLICY", "BACKUP_POLICY"])
    error_message = "The plan must keep service control and tag policies and enable backup policies."
  }
  assert {
    condition     = aws_organizations_organization.this.aws_service_access_principals == toset(["iam.amazonaws.com", "sso.amazonaws.com", "guardduty.amazonaws.com", "backup.amazonaws.com"])
    error_message = "The plan must keep IAM, IAM Identity Center, and GuardDuty access and add AWS Backup."
  }
}

run "omitted_policy_type" {
  command = plan
  variables {
    additional_policy_types = ["BACKUP_POLICY"]
  }
  override_data {
    target = data.aws_organizations_organization.current
    values = {
      enabled_policy_types          = ["SERVICE_CONTROL_POLICY", "TAG_POLICY"]
      aws_service_access_principals = ["sso.amazonaws.com"]
    }
  }
  expect_failures = [aws_organizations_organization.this]
}

run "omitted_trusted_service" {
  command = plan
  variables {
    service_access_principals = ["backup.amazonaws.com"]
  }
  override_data {
    target = data.aws_organizations_organization.current
    values = {
      enabled_policy_types          = ["SERVICE_CONTROL_POLICY"]
      aws_service_access_principals = ["sso.amazonaws.com", "guardduty.amazonaws.com"]
    }
  }
  expect_failures = [aws_organizations_organization.this]
}

run "accounts_and_units" {
  command = plan
  assert {
    condition     = toset(keys(aws_organizations_organizational_unit.parent)) == toset(["Infrastructure", "Workloads"]) && alltrue([for unit in aws_organizations_organizational_unit.parent : unit.parent_id == "r-0000"])
    error_message = "Top-level units must sit under the organization root."
  }
  assert {
    condition     = keys(aws_organizations_organizational_unit.nested) == ["Workloads/Prod"] && aws_organizations_organizational_unit.nested["Workloads/Prod"].name == "Prod" && aws_organizations_organizational_unit.nested["Workloads/Prod"].parent_id == "ou-0000-parent00"
    error_message = "A nested unit must take its own name and sit under its parent."
  }
  assert {
    condition     = { for key, account in aws_organizations_account.this : key => account.name } == { identity = "identity", prod = "production" }
    error_message = "An account must be named after its key unless name is set."
  }
  assert {
    condition     = aws_organizations_account.this["prod"].parent_id == "ou-0000-nested00" && aws_organizations_account.this["identity"].parent_id == "ou-0000-parent00"
    error_message = "Each account must land in its organizational unit."
  }
  assert {
    condition     = aws_organizations_delegated_administrator.this["sso.amazonaws.com"].account_id == "111111111111"
    error_message = "The named account must administer the delegated service."
  }
}

run "policies_attach_to_units" {
  command = plan
  assert {
    condition     = { for key, attachment in aws_organizations_policy_attachment.this : key => attachment.target_id } == { "guardrails Infrastructure" = "ou-0000-parent00", "guardrails Workloads" = "ou-0000-parent00" }
    error_message = "A policy must attach to exactly its listed units."
  }
}

run "nested_unit_without_parent" {
  command = plan
  variables {
    organizational_units     = ["Infrastructure", "Workloads/Prod"]
    service_control_policies = {}
  }
  expect_failures = [var.organizational_units]
}

run "account_in_unknown_unit" {
  command = plan
  variables {
    accounts = {
      identity = { email = "aws+identity@example.com", organizational_unit = "Elsewhere" }
    }
  }
  expect_failures = [var.accounts]
}

run "shared_account_email" {
  command = plan
  variables {
    accounts = {
      identity = { email = "aws@example.com", organizational_unit = "Infrastructure" }
      prod     = { email = "AWS@example.com", organizational_unit = "Workloads/Prod" }
    }
  }
  expect_failures = [var.accounts]
}

run "unknown_delegated_administrator" {
  command = plan
  variables {
    delegated_administrators = { "sso.amazonaws.com" = "missing" }
  }
  expect_failures = [var.delegated_administrators]
}
