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
  description = "ID of the account that administers IAM Identity Center; the provider rejects credentials for another account."
  type        = string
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
}

variable "create_groups" {
  description = "Create the groups that grants name. Set false when an identity provider syncs them through SCIM."
  type        = bool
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
}
