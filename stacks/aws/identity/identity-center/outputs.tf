output "permission_sets" {
  description = "ARN and name of each permission set, keyed by persona."
  value       = module.identity_center.permission_sets
}

output "assignments" {
  description = "Every resulting assignment as principal type, principal name, permission set name, and account name."
  value       = module.identity_center.assignments
}
