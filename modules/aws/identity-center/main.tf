data "aws_ssoadmin_instances" "this" {
  lifecycle {
    postcondition {
      condition     = length(self.arns) == 1
      error_message = "Expected one IAM Identity Center instance in this account and region. Enable the organization instance in the management account, use its home region, and delegate its administration to this account first."
    }
  }
}

locals {
  instance_arn      = one(data.aws_ssoadmin_instances.this.arns)
  identity_store_id = one(data.aws_ssoadmin_instances.this.identity_store_ids)
  granted_groups    = toset([for grant in var.grants : grant.group if grant.group != null])
  users             = toset([for grant in var.grants : grant.user if grant.user != null])
  group_ids = merge(
    { for name, group in aws_identitystore_group.this : name => group.group_id },
    { for name, group in data.aws_identitystore_group.this : name => group.group_id },
  )
  assignments = merge([for grant in var.grants : {
    for account in grant.accounts :
    "${grant.permission_set} ${account} ${grant.group != null ? "group" : "user"} ${coalesce(grant.group, grant.user)}" => {
      permission_set = grant.permission_set
      account        = account
      type           = grant.group != null ? "GROUP" : "USER"
      name           = coalesce(grant.group, grant.user)
    }
  }]...)
}

resource "aws_identitystore_group" "this" {
  for_each          = var.managed_groups
  identity_store_id = local.identity_store_id
  display_name      = each.key
  lifecycle { prevent_destroy = true }
}

data "aws_identitystore_group" "this" {
  for_each          = setsubtract(local.granted_groups, var.managed_groups)
  identity_store_id = local.identity_store_id
  alternate_identifier {
    unique_attribute {
      attribute_path  = "DisplayName"
      attribute_value = each.key
    }
  }
}

data "aws_identitystore_user" "this" {
  for_each          = local.users
  identity_store_id = local.identity_store_id
  alternate_identifier {
    unique_attribute {
      attribute_path  = "UserName"
      attribute_value = each.key
    }
  }
}

resource "aws_ssoadmin_permission_set" "this" {
  for_each         = var.permission_sets
  instance_arn     = local.instance_arn
  name             = each.value.name
  description      = each.value.description
  session_duration = each.value.session_duration
}

resource "aws_ssoadmin_account_assignment" "this" {
  for_each           = local.assignments
  instance_arn       = local.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.this[each.value.permission_set].arn
  principal_type     = each.value.type
  principal_id       = each.value.type == "GROUP" ? local.group_ids[each.value.name] : data.aws_identitystore_user.this[each.value.name].user_id
  target_type        = "AWS_ACCOUNT"
  target_id          = var.accounts[each.value.account]
}

# Removing a policy re-provisions its permission set in every assigned account, so
# policies depend on the assignments and are destroyed before them.
resource "aws_ssoadmin_managed_policy_attachment" "this" {
  for_each = { for pair in flatten([
    for key, set in var.permission_sets : [for arn in set.managed_policy_arns : { key = key, arn = arn }]
  ]) : "${pair.key} ${pair.arn}" => pair }
  instance_arn       = local.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.this[each.value.key].arn
  managed_policy_arn = each.value.arn
  depends_on         = [aws_ssoadmin_account_assignment.this]
}

resource "aws_ssoadmin_permission_set_inline_policy" "this" {
  for_each           = { for key, set in var.permission_sets : key => set.inline_policy_json if set.inline_policy_json != null }
  instance_arn       = local.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.this[each.key].arn
  inline_policy      = each.value
  depends_on         = [aws_ssoadmin_account_assignment.this]
}
