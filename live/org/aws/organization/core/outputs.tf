output "organization_id" {
  description = "ID of the organization, for aws:PrincipalOrgID conditions."
  value       = module.stack.organization_id
}
output "account_ids" {
  description = "Member account IDs. Copy each into aws_account_id of that environment's roots and into accounts of the identity environment."
  value       = module.stack.account_ids
}
output "organizational_unit_ids" {
  description = "Organizational unit IDs keyed by path."
  value       = module.stack.organizational_unit_ids
}
