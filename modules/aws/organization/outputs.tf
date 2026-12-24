output "organization_id" {
  description = "ID of the organization, for aws:PrincipalOrgID conditions."
  value       = aws_organizations_organization.this.id
}

output "management_account_id" {
  description = "ID of the management account that owns the organization."
  value       = aws_organizations_organization.this.master_account_id
}

output "account_ids" {
  description = "Member account IDs, keyed like the accounts input."
  value       = { for key, account in aws_organizations_account.this : key => account.id }
}

output "organizational_unit_ids" {
  description = "Organizational unit IDs keyed by path."
  value       = local.unit_ids
}
