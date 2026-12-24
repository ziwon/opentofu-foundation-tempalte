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

variable "grants" {
  description = "IAM Identity Center users who get a persona in the management account. Keep this list short."
  type = list(object({
    persona = string
    user    = string
  }))
  nullable = false
}
