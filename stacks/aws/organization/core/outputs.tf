output "organization_id" {
  description = "ID of the organization, for aws:PrincipalOrgID conditions."
  value       = module.organization.organization_id
}

output "account_ids" {
  description = "Member account IDs, keyed like the accounts input."
  value       = module.organization.account_ids
}

output "organizational_unit_ids" {
  description = "Organizational unit IDs keyed by path."
  value       = module.organization.organizational_unit_ids
}
