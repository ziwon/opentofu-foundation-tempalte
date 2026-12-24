variables {
  context              = { "id" : "starter-fixture-org", "tags" : { "project" : "starter", "environment" : "org", "managed_by" : "iac" } }
  organizational_units = ["Infrastructure", "Workloads", "Workloads/Prod"]
  accounts = {
    identity = { email = "aws+identity@example.com", organizational_unit = "Infrastructure" }
    prod     = { email = "aws+prod@example.com", organizational_unit = "Workloads/Prod" }
  }
  identity_center_account = "identity"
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

run "accounts_are_vended" {
  command = plan
  assert {
    condition     = keys(output.account_ids) == ["identity", "prod"] && keys(output.organizational_unit_ids) == ["Infrastructure", "Workloads", "Workloads/Prod"]
    error_message = "The stack must expose every member account and organizational unit."
  }
}

run "guardrails" {
  command = plan
  assert {
    condition     = alltrue([for statement in local.guardrails.Statement : statement.Effect == "Deny"])
    error_message = "Guardrails must only deny. FullAWSAccess already allows everything that IAM allows."
  }
  assert {
    condition = one([for statement in local.guardrails.Statement : statement.Condition if statement.Sid == "DenyRootUser"]) == {
      ArnLike = { "aws:PrincipalArn" = "arn:aws:iam::*:root" }
      Null    = { "aws:AssumedRoot" = "true" }
    }
    error_message = "The root user must be denied without blocking centralized sts:AssumeRoot sessions."
  }
  assert {
    condition     = length(jsonencode(local.guardrails)) <= 5120
    error_message = "AWS accepts at most 5120 characters in a service control policy."
  }
}
