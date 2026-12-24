variable "context" {
  description = "Deployment identity and standard tags from the root context module."
  type = object({
    id   = string
    tags = map(string)
  })
  nullable = false
}

variable "accounts" {
  description = "AWS account IDs that grants refer to, keyed by a short name."
  type        = map(string)
  nullable    = false
}

variable "managed_groups" {
  description = "Group names to create and keep independently of grants. Other granted groups must already exist."
  type        = set(string)
  default     = []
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
    condition     = alltrue([for grant in var.grants : contains(keys(local.personas), grant.persona)])
    error_message = "Each grant names a persona from personas.tf: ${join(", ", keys(local.personas))}."
  }
}

variable "permission_set_prefix" {
  description = "Prefix for permission set names, which are unique within an IAM Identity Center instance."
  type        = string
  default     = ""
  nullable    = false
}
