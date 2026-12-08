# payroll-api storage (#22). Not applied yet: no backend, no account (M4 brings AWS identity). Scanned in CI.
terraform {
  required_version = ">= 1.9"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.75" }
  }
}

provider "aws" {
  region = "us-east-1"
  default_tags {
    tags = { service = "payroll-api", owner = "platform-security" }
  }
}

variable "account_id" {
  description = "AWS account for payroll-api (set by the deploy pipeline in M4)."
  type        = string
}

module "access_logs" {
  source     = "../modules/s3-bucket"
  name       = "payroll-api-access-logs"
  kind       = "access-logs"
  account_id = var.account_id
}

# Payroll export files (PII). The secure defaults need no options.
module "exports" {
  source            = "../modules/s3-bucket"
  name              = "payroll-api-exports"
  access_log_bucket = module.access_logs.id
  account_id        = var.account_id
}
