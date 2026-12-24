variables {
  managed_groups = ["aws-viewers"]
  accounts       = { dev = "111111111111", prod = "222222222222" }
  permission_sets = {
    viewer = {
      name                = "Viewer"
      description         = "Fixture"
      session_duration    = "PT8H"
      managed_policy_arns = ["arn:aws:iam::aws:policy/job-function/ViewOnlyAccess"]
    }
    operator = {
      name               = "Operator"
      description        = "Fixture"
      inline_policy_json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
  grants = [
    { permission_set = "viewer", group = "aws-viewers", accounts = ["dev", "prod"] },
    { permission_set = "operator", user = "alex@example.com", accounts = ["dev"] },
  ]
}

mock_provider "aws" {
  mock_data "aws_ssoadmin_instances" {
    defaults = { arns = ["arn:aws:sso:::instance/ssoins-0000000000000000"], identity_store_ids = ["d-0000000000"] }
  }
  mock_resource "aws_ssoadmin_permission_set" {
    defaults = { arn = "arn:aws:sso:::permissionSet/ssoins-0000000000000000/ps-0000000000000000" }
  }
  mock_resource "aws_identitystore_group" {
    defaults = { group_id = "aaaaaaaa-0000-0000-0000-000000000000" }
  }
  mock_data "aws_identitystore_group" {
    defaults = { group_id = "bbbbbbbb-0000-0000-0000-000000000000" }
  }
  mock_data "aws_identitystore_user" {
    defaults = { user_id = "cccccccc-0000-0000-0000-000000000000" }
  }
}

run "grants_become_assignments" {
  command = plan
  assert {
    condition = { for key, assignment in aws_ssoadmin_account_assignment.this : key => [assignment.principal_type, assignment.principal_id, assignment.target_id] } == {
      "viewer dev group aws-viewers"       = ["GROUP", "aaaaaaaa-0000-0000-0000-000000000000", "111111111111"]
      "viewer prod group aws-viewers"      = ["GROUP", "aaaaaaaa-0000-0000-0000-000000000000", "222222222222"]
      "operator dev user alex@example.com" = ["USER", "cccccccc-0000-0000-0000-000000000000", "111111111111"]
    }
    error_message = "Each grant must become one assignment per listed account and nothing else."
  }
  assert {
    condition     = keys(aws_identitystore_group.this) == ["aws-viewers"] && length(data.aws_identitystore_group.this) == 0
    error_message = "The module must create the groups listed in managed_groups."
  }
  assert {
    condition     = length(output.assignments) == 3 && contains(output.assignments, { type = "USER", principal = "alex@example.com", permission_set = "Operator", account = "dev" })
    error_message = "The assignments output must list who can do what, and where."
  }
}

run "removing_all_grants_keeps_managed_groups" {
  command = plan
  variables {
    grants = []
  }
  assert {
    condition     = keys(aws_identitystore_group.this) == ["aws-viewers"] && length(aws_ssoadmin_account_assignment.this) == 0
    error_message = "Revoking the last account assignment must keep the group and its membership."
  }
}

run "permission_set_policies" {
  command = plan
  assert {
    condition     = aws_ssoadmin_permission_set.this["viewer"].session_duration == "PT8H" && aws_ssoadmin_permission_set.this["operator"].session_duration == "PT1H"
    error_message = "Sessions must last one hour unless a permission set asks for more."
  }
  assert {
    condition     = [for attachment in values(aws_ssoadmin_managed_policy_attachment.this) : attachment.managed_policy_arn] == ["arn:aws:iam::aws:policy/job-function/ViewOnlyAccess"] && keys(aws_ssoadmin_permission_set_inline_policy.this) == ["operator"]
    error_message = "Each permission set must receive exactly its own policies."
  }
}

run "synced_groups_are_looked_up" {
  command = plan
  variables {
    managed_groups = []
  }
  assert {
    condition     = length(aws_identitystore_group.this) == 0 && aws_ssoadmin_account_assignment.this["viewer dev group aws-viewers"].principal_id == "bbbbbbbb-0000-0000-0000-000000000000"
    error_message = "With SCIM, grants must use the identity provider's groups and create none."
  }
}

run "synced_and_managed_groups_can_coexist" {
  command = plan
  variables {
    grants = [
      { permission_set = "viewer", group = "aws-viewers", accounts = ["dev"] },
      { permission_set = "operator", group = "synced-operators", accounts = ["prod"] },
    ]
  }
  assert {
    condition = (
      keys(aws_identitystore_group.this) == ["aws-viewers"] &&
      keys(data.aws_identitystore_group.this) == ["synced-operators"] &&
      aws_ssoadmin_account_assignment.this["operator prod group synced-operators"].principal_id == "bbbbbbbb-0000-0000-0000-000000000000"
    )
    error_message = "Look up the synced group and give its ID to the production assignment."
  }
}

run "missing_instance" {
  command = plan
  override_data {
    target = data.aws_ssoadmin_instances.this
    values = { arns = [], identity_store_ids = [] }
  }
  expect_failures = [data.aws_ssoadmin_instances.this]
}

run "grant_with_group_and_user" {
  command = plan
  variables {
    grants = [{ permission_set = "viewer", group = "aws-viewers", user = "alex@example.com", accounts = ["dev"] }]
  }
  expect_failures = [var.grants]
}

run "grant_for_unknown_account" {
  command = plan
  variables {
    grants = [{ permission_set = "viewer", group = "aws-viewers", accounts = ["qa"] }]
  }
  expect_failures = [var.grants]
}

run "grant_for_unknown_permission_set" {
  command = plan
  variables {
    grants = [{ permission_set = "admin", group = "aws-viewers", accounts = ["dev"] }]
  }
  expect_failures = [var.grants]
}

run "two_names_for_one_account" {
  command = plan
  variables {
    accounts = { dev = "111111111111", prod = "111111111111" }
  }
  expect_failures = [var.accounts]
}

run "placeholder_accounts_may_repeat" {
  command = plan
  variables {
    accounts = { dev = "000000000000", prod = "000000000000" }
  }
}

run "session_longer_than_identity_center_allows" {
  command = plan
  variables {
    permission_sets = {
      viewer   = { name = "Viewer", description = "Fixture", session_duration = "PT13H" }
      operator = { name = "Operator", description = "Fixture" }
    }
  }
  expect_failures = [var.permission_sets]
}
