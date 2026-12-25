variable "organizational_units" {
  description = "Organizational unit paths, at most two levels deep, such as Workloads and Workloads/Prod."
  type        = set(string)
  nullable    = false
  validation {
    condition     = alltrue([for path in var.organizational_units : can(regex("^[^/]{1,128}(/[^/]{1,128})?$", path))])
    error_message = "Write an organizational unit as <name> or <parent>/<name>, with 1 to 128 characters per name."
  }
  validation {
    condition     = alltrue([for path in var.organizational_units : contains(var.organizational_units, split("/", path)[0])])
    error_message = "List the parent of every nested organizational unit too."
  }
}

variable "accounts" {
  description = "Member accounts keyed by a stable short name, which is also the AWS account name unless name is set."
  type = map(object({
    name                = optional(string)
    email               = string
    organizational_unit = string
  }))
  nullable = false
  validation {
    condition     = alltrue([for account in values(var.accounts) : contains(var.organizational_units, account.organizational_unit)])
    error_message = "Place every account in one of the listed organizational_units."
  }
  validation {
    condition     = length(distinct([for account in values(var.accounts) : lower(account.email)])) == length(var.accounts)
    error_message = "AWS accepts an email address for only one account. Use a distinct address per account, such as aws+dev@example.com."
  }
}

variable "delegated_administrators" {
  description = "Account key that administers each AWS service principal on behalf of the management account."
  type        = map(string)
  default     = {}
  nullable    = false
  validation {
    condition     = alltrue([for account in values(var.delegated_administrators) : contains(keys(var.accounts), account)])
    error_message = "A delegated administrator must be a key of accounts."
  }
}

variable "additional_policy_types" {
  description = "AWS Organizations policy types to keep or enable in addition to SERVICE_CONTROL_POLICY."
  type        = set(string)
  default     = []
  nullable    = false
}

variable "service_access_principals" {
  description = "Further AWS services with trusted access to the organization. IAM and every delegated service are always included."
  type        = set(string)
  default     = []
  nullable    = false
}

variable "service_control_policies" {
  description = "Service control policies keyed by a stable short name, and the organizational unit paths they attach to."
  type = map(object({
    name                 = string
    description          = string
    content_json         = string
    organizational_units = set(string)
  }))
  default  = {}
  nullable = false
  validation {
    condition = alltrue(flatten([for policy in values(var.service_control_policies) : [
      for path in policy.organizational_units : contains(var.organizational_units, path)
    ]]))
    error_message = "Attach service control policies only to listed organizational_units."
  }
}
