data "aws_organizations_organization" "current" {}

locals {
  enabled_policy_types      = setunion(["SERVICE_CONTROL_POLICY"], var.additional_policy_types)
  service_access_principals = setunion(var.service_access_principals, keys(var.delegated_administrators), ["iam.amazonaws.com"])
  missing_policy_types      = setsubtract(data.aws_organizations_organization.current.enabled_policy_types, local.enabled_policy_types)
  missing_principals        = setsubtract(data.aws_organizations_organization.current.aws_service_access_principals, local.service_access_principals)

  parent_units = toset([for path in var.organizational_units : path if !strcontains(path, "/")])
  nested_units = setsubtract(var.organizational_units, local.parent_units)
  unit_ids = merge(
    { for path, unit in aws_organizations_organizational_unit.parent : path => unit.id },
    { for path, unit in aws_organizations_organizational_unit.nested : path => unit.id },
  )
}

resource "aws_organizations_organization" "this" {
  feature_set                   = "ALL"
  enabled_policy_types          = local.enabled_policy_types
  aws_service_access_principals = local.service_access_principals
  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = length(local.missing_policy_types) == 0
      error_message = "Add ${join(", ", local.missing_policy_types)} to additional_policy_types to keep these policy types enabled."
    }
    precondition {
      condition     = length(local.missing_principals) == 0
      error_message = "Add ${join(", ", local.missing_principals)} to service_access_principals to preserve trusted access."
    }
  }
}

# Member accounts get no root credentials. The management account performs the few
# root-only tasks through short sts:AssumeRoot sessions instead.
resource "aws_iam_organizations_features" "root_access" {
  enabled_features = ["RootCredentialsManagement", "RootSessions"]
  depends_on       = [aws_organizations_organization.this]
}

resource "aws_organizations_organizational_unit" "parent" {
  for_each  = local.parent_units
  name      = each.key
  parent_id = one(aws_organizations_organization.this.roots).id
}

resource "aws_organizations_organizational_unit" "nested" {
  for_each  = local.nested_units
  name      = split("/", each.key)[1]
  parent_id = aws_organizations_organizational_unit.parent[split("/", each.key)[0]].id
}

resource "aws_organizations_account" "this" {
  for_each   = var.accounts
  name       = coalesce(each.value.name, each.key)
  email      = each.value.email
  parent_id  = local.unit_ids[each.value.organizational_unit]
  depends_on = [aws_iam_organizations_features.root_access]
  lifecycle { prevent_destroy = true }
}

resource "aws_organizations_delegated_administrator" "this" {
  for_each          = var.delegated_administrators
  service_principal = each.key
  account_id        = aws_organizations_account.this[each.value].id
}

resource "aws_organizations_policy" "this" {
  for_each    = var.service_control_policies
  type        = "SERVICE_CONTROL_POLICY"
  name        = each.value.name
  description = each.value.description
  content     = each.value.content_json
  depends_on  = [aws_organizations_organization.this]
}

resource "aws_organizations_policy_attachment" "this" {
  for_each = { for pair in flatten([
    for key, policy in var.service_control_policies : [for path in policy.organizational_units : { policy = key, unit = path }]
  ]) : "${pair.policy} ${pair.unit}" => pair }
  policy_id = aws_organizations_policy.this[each.value.policy].id
  target_id = local.unit_ids[each.value.unit]
}
