variable "accounts" {
  description = "AWS account IDs that grants refer to, keyed by a short name."
  type        = map(string)
  nullable    = false
  validation {
    condition     = alltrue([for id in values(var.accounts) : can(regex("^[0-9]{12}$", id))])
    error_message = "An AWS account ID contains 12 digits."
  }
  validation {
    # The all-zero placeholder may repeat, so an unconfigured checkout still validates.
    condition     = length(distinct([for id in values(var.accounts) : id if id != "000000000000"])) == length([for id in values(var.accounts) : id if id != "000000000000"])
    error_message = "Two account names share one account ID, so a grant for one would also open the other."
  }
}

variable "permission_sets" {
  description = "Permission sets keyed by the short name that grants refer to."
  type = map(object({
    name                = string
    description         = string
    session_duration    = optional(string, "PT1H")
    managed_policy_arns = optional(set(string), [])
    inline_policy_json  = optional(string)
  }))
  nullable = false
  validation {
    condition     = alltrue([for set in values(var.permission_sets) : can(regex("^[A-Za-z0-9_+=,.@-]{1,32}$", set.name))])
    error_message = "Permission set names have at most 32 letters, digits, or _+=,.@- characters."
  }
  validation {
    condition     = alltrue([for set in values(var.permission_sets) : can(regex("^PT([1-9]|1[0-2])H$", set.session_duration))])
    error_message = "Write session_duration in whole hours from PT1H to PT12H."
  }
}

variable "managed_groups" {
  description = "Group names to create and keep independently of grants. Other granted groups must already exist."
  type        = set(string)
  default     = []
  nullable    = false
}

variable "grants" {
  description = "Who gets which permission set in which accounts. Each grant names exactly one group or user."
  type = list(object({
    permission_set = string
    group          = optional(string)
    user           = optional(string)
    accounts       = set(string)
  }))
  nullable = false
  validation {
    condition     = alltrue([for grant in var.grants : (grant.group == null) != (grant.user == null)])
    error_message = "Each grant names either a group or a user."
  }
  validation {
    condition     = alltrue([for grant in var.grants : contains(keys(var.permission_sets), grant.permission_set)])
    error_message = "Each grant names a key of permission_sets."
  }
  validation {
    condition     = alltrue([for grant in var.grants : length(grant.accounts) > 0 && length(setsubtract(grant.accounts, keys(var.accounts))) == 0])
    error_message = "Each grant lists at least one account, and only keys of accounts."
  }
}
