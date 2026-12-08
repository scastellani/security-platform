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

module "access_logs" {
  source = "../modules/s3-bucket"
  name   = "payroll-api-access-logs"
  kind   = "access-logs"
}

# Payroll export files (PII). The secure defaults need no options.
module "exports" {
  source            = "../modules/s3-bucket"
  name              = "payroll-api-exports"
  access_log_bucket = module.access_logs.id
}
