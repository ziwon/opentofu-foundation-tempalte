variables {
  managed_groups = ["aws-viewers", "aws-developers", "aws-operators", "aws-prod-operators"]
  context        = { "id" : "starter-fixture-identity", "tags" : { "project" : "starter", "environment" : "identity", "managed_by" : "iac" } }
  accounts       = { dev = "111111111111", prod = "222222222222" }
  grants = [
    { persona = "viewer", group = "aws-viewers", accounts = ["dev"] },
    { persona = "developer", group = "aws-developers", accounts = ["dev"] },
    { persona = "viewer", group = "aws-developers", accounts = ["prod"] },
    { persona = "operator", group = "aws-operators", accounts = ["dev"] },
    { persona = "viewer", group = "aws-operators", accounts = ["prod"] },
    { persona = "operator", group = "aws-prod-operators", accounts = ["prod"] },
  ]
}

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

run "grants_map_personas_to_accounts" {
  command = plan
  assert {
    condition = toset([for item in output.assignments : "${item.principal} ${item.permission_set} ${item.account}"]) == toset([
      "aws-viewers Viewer dev",
      "aws-developers Developer dev",
      "aws-developers Viewer prod",
      "aws-operators Operator dev",
      "aws-operators Viewer prod",
      "aws-prod-operators Operator prod",
    ])
    error_message = "Each group must get exactly its granted persona in exactly the listed accounts."
  }
  assert {
    condition     = keys(output.permission_sets) == ["developer", "operator", "viewer"]
    error_message = "The stack must create only permission sets that a grant uses."
  }
}

run "management_account_permission_sets_are_separate" {
  command = plan
  variables {
    permission_set_prefix = "Org"
    managed_groups        = []
    accounts              = { org = "333333333333" }
    grants                = [{ persona = "billing", user = "alex@example.com", accounts = ["org"] }]
  }
  assert {
    condition     = output.permission_sets.billing.name == "OrgBilling"
    error_message = "The prefix must keep permission set names distinct within one instance."
  }
}

run "only_operators_and_billing_can_change_anything" {
  command = plan
  assert {
    condition = { for key, persona in local.personas : key => persona.managed_policy_arns } == {
      viewer    = ["arn:aws:iam::aws:policy/job-function/ViewOnlyAccess"]
      developer = ["arn:aws:iam::aws:policy/job-function/ViewOnlyAccess"]
      operator  = ["arn:aws:iam::aws:policy/AdministratorAccess"]
      billing   = ["arn:aws:iam::aws:policy/job-function/Billing"]
    }
    error_message = "Viewers and developers must not receive a managed policy that writes or reads stored data."
  }
}

run "developer_reaches_only_marked_resources" {
  command = plan
  assert {
    condition = { for statement in local.personas.developer.statements : statement.Sid => statement.Resource if !can(statement.Condition) } == {
      ShellAndTunnels = [
        "arn:aws:ssm:*:*:document/SSM-SessionManagerRunShell",
        "arn:aws:ssm:*:*:document/AWS-StartPortForwardingSession",
        "arn:aws:ssm:*:*:document/AWS-StartPortForwardingSessionToRemoteHost",
      ]
      DatabaseLogin = "arn:aws:rds-db:*:*:dbuser:*/developer"
    }
    error_message = "A developer statement without a condition must name session documents or one database user."
  }
  assert {
    condition = { for statement in local.personas.developer.statements : statement.Sid => statement.Condition.StringEquals if can(statement.Condition) } == {
      ConnectToMarkedInstances = { "ssm:resourceTag/access" = "developer" }
      OwnSessions              = { "ssm:resourceTag/aws:ssmmessages:session-id" = "$${aws:userid}" }
      MarkedBuckets            = { "aws:ResourceTag/access" = "developer" }
      MarkedBucketKeys         = { "aws:ResourceTag/access" = "developer" }
    }
    error_message = "Developers must reach only their own sessions and instances, buckets, and keys that are marked for them."
  }
  assert {
    condition     = toset([for action in flatten(local.personas.developer.statements[*].Action) : split(":", action)[0]]) == toset(["kms", "rds-db", "s3", "ssm", "ssmmessages"])
    error_message = "Developer access beyond viewing must stay within EC2 sessions, RDS login, and S3 with its keys."
  }
}

run "unknown_persona" {
  command = plan
  variables {
    grants = [{ persona = "admin", group = "aws-viewers", accounts = ["dev"] }]
  }
  expect_failures = [var.grants]
}
