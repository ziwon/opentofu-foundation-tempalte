variable "context" {
  description = "Deployment identity and standard tags from the root context module."
  type = object({
    id   = string
    tags = map(string)
  })
  nullable = false
}

variable "organizational_units" {
  description = "Organizational unit paths, at most two levels deep. The guardrails attach to every top-level unit."
  type        = set(string)
  nullable    = false
}

variable "accounts" {
  description = "Member accounts keyed by a stable short name, normally the environment that deploys into the account."
  type = map(object({
    name                = optional(string)
    email               = string
    organizational_unit = string
  }))
  nullable = false
}

variable "identity_center_account" {
  description = "Key of the member account that administers IAM Identity Center for the organization."
  type        = string
  nullable    = false
}

variable "additional_policy_types" {
  description = "AWS Organizations policy types to keep or enable in addition to SERVICE_CONTROL_POLICY."
  type        = set(string)
  default     = []
  nullable    = false
}

variable "service_access_principals" {
  description = "Further AWS services with trusted access to the organization. IAM and IAM Identity Center are always included."
  type        = set(string)
  default     = []
  nullable    = false
}
