module "identity_center" {
  source         = "../../../../modules/aws/identity-center"
  accounts       = var.accounts
  managed_groups = var.managed_groups
  permission_sets = {
    for key, persona in local.personas : key => {
      name                = "${var.permission_set_prefix}${title(key)}"
      description         = "${persona.description}. Managed by ${var.context.id}."
      session_duration    = persona.session_duration
      managed_policy_arns = persona.managed_policy_arns
      inline_policy_json  = length(persona.statements) == 0 ? null : jsonencode({ Version = "2012-10-17", Statement = persona.statements })
    } if contains(var.grants[*].persona, key)
  }
  grants = [for grant in var.grants : {
    permission_set = grant.persona
    group          = grant.group
    user           = grant.user
    accounts       = grant.accounts
  }]
}
