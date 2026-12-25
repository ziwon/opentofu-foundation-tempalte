variable "namespace" {
  description = "Lowercase namespace used in resource names and labels."
  type        = string
}

variable "name" {
  description = "Lowercase name used in resource names and labels."
  type        = string
}

variable "environment" {
  description = "Lowercase environment used in resource names and labels."
  type        = string
}

variable "region" {
  description = "Home region of the IAM Identity Center instance."
  type        = string
}

variable "aws_account_id" {
  description = "ID of the delegated IAM Identity Center administrator account."
  type        = string
  nullable    = false
  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "An AWS account ID contains 12 digits."
  }
}

variable "tags" {
  description = "Additional portable tags or labels; standard context tags are reserved."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "accounts" {
  description = "Member account IDs that grants refer to, keyed by a short name. The management account belongs to the org environment."
  type        = map(string)
  nullable    = false
  validation {
    condition     = lookup(var.accounts, "identity", null) == var.aws_account_id
    error_message = "accounts.identity must match the delegated administrator's aws_account_id."
  }
}

variable "account_names" {
  description = "AWS account names for members whose names differ from their keys in accounts."
  type        = map(string)
  default     = {}
  nullable    = false
  validation {
    condition     = length(setsubtract(keys(var.account_names), keys(var.accounts))) == 0
    error_message = "Each account_names key must also appear in accounts."
  }
}

variable "managed_groups" {
  description = "Group names to create and keep independently of grants. Other granted groups must already exist."
  type        = set(string)
  nullable    = false
}

variable "grants" {
  description = "Who gets which persona in which accounts. Each grant names exactly one group or user."
  type = list(object({
    persona  = string
    group    = optional(string)
    user     = optional(string)
    accounts = set(string)
  }))
  nullable = false
  validation {
    condition = length(setintersection(
      [for grant in var.grants : [grant.group, grant.user] if contains(grant.accounts, "identity")],
      [for grant in var.grants : [grant.group, grant.user] if length(setsubtract(grant.accounts, ["identity"])) > 0],
    )) == 0
    error_message = "A group or user with access to identity cannot also have a grant for another account."
  }
}
