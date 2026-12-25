output "permission_sets" {
  description = "ARN and name of each permission set, keyed like the permission_sets input."
  value       = { for key, set in aws_ssoadmin_permission_set.this : key => { arn = set.arn, name = set.name } }
}

output "assignments" {
  description = "Every resulting assignment as principal type, principal name, permission set name, and account name."
  value = [for assignment in values(local.assignments) : {
    type           = assignment.type
    principal      = assignment.name
    permission_set = var.permission_sets[assignment.permission_set].name
    account        = assignment.account
  }]
}
