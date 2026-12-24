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
  description = "AWS region for this deployment. AWS Organizations itself is global."
  type        = string
}
variable "aws_account_id" {
  description = "ID of the organization's management account; the provider rejects credentials for another account."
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
  nullable    = false
}

variable "service_access_principals" {
  description = "Further AWS services with trusted access to the organization. IAM and IAM Identity Center are always included."
  type        = set(string)
  nullable    = false
}
