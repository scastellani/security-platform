variable "name" {
  description = "Globally unique bucket name."
  type        = string
  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.name))
    error_message = "name: 3-63 chars, lowercase letters, digits and hyphens."
  }
}

variable "account_id" {
  description = "AWS account that owns the bucket (key policy, log-delivery condition). An input, not a lookup, so a plan needs no AWS API call."
  type        = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "account_id: 12 digits."
  }
}

variable "kind" {
  description = "\"data\" (default) or \"access-logs\" (the destination for other buckets' server access logs)."
  type        = string
  default     = "data"
  validation {
    condition     = contains(["data", "access-logs"], var.kind)
    error_message = "kind must be \"data\" or \"access-logs\"."
  }
}

variable "access_log_bucket" {
  description = "Bucket that receives this bucket's server access logs. Required for kind = \"data\"."
  type        = string
  default     = null
  validation {
    condition     = var.kind != "data" || var.access_log_bucket != null
    error_message = "access_log_bucket is required for kind = \"data\": every data bucket's access is logged."
  }
}

variable "tags" {
  description = "Extra tags."
  type        = map(string)
  default     = {}
}
