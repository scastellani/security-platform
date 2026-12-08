# Tests against a mocked AWS provider: `apply` here creates nothing real, so no credentials and no cost. Run: terraform test (in the module dir).
mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }
}

variables {
  name              = "payroll-exports-test"
  access_log_bucket = "payroll-access-logs-test"
}

run "data_bucket_is_locked_down_by_default" {
  command = apply

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.this.block_public_acls,
      aws_s3_bucket_public_access_block.this.block_public_policy,
      aws_s3_bucket_public_access_block.this.ignore_public_acls,
      aws_s3_bucket_public_access_block.this.restrict_public_buckets,
    ])
    error_message = "all four public access block flags must be on"
  }
  assert {
    condition     = aws_s3_bucket_ownership_controls.this.rule[0].object_ownership == "BucketOwnerEnforced"
    error_message = "ACLs must be disabled"
  }
  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Enabled"
    error_message = "versioning must be on"
  }
  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default).sse_algorithm == "aws:kms"
    error_message = "data buckets use a customer-managed KMS key"
  }
  assert {
    condition     = aws_kms_key.this[0].enable_key_rotation
    error_message = "key rotation must be on"
  }
  assert {
    condition     = aws_s3_bucket_logging.this[0].target_bucket == "payroll-access-logs-test"
    error_message = "access logs must go to the given bucket"
  }
  assert {
    condition     = strcontains(aws_s3_bucket_policy.this.policy, "aws:SecureTransport")
    error_message = "policy must deny non-TLS access"
  }
}

run "data_bucket_without_logging_is_refused" {
  command = plan
  variables {
    access_log_bucket = null
  }
  expect_failures = [var.access_log_bucket]
}

run "bad_name_is_refused" {
  command = plan
  variables {
    name = "Payroll_Exports"
  }
  expect_failures = [var.name]
}

run "access_log_bucket_uses_sse_s3_and_accepts_log_delivery" {
  command = apply
  variables {
    name              = "payroll-access-logs-test"
    kind              = "access-logs"
    access_log_bucket = null
  }
  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default).sse_algorithm == "AES256"
    error_message = "log buckets use SSE-S3 (log delivery doesn't support SSE-KMS)"
  }
  assert {
    condition     = length(aws_kms_key.this) == 0 && length(aws_s3_bucket_logging.this) == 0
    error_message = "log buckets get no KMS key and don't log to themselves"
  }
  assert {
    condition     = strcontains(aws_s3_bucket_policy.this.policy, "logging.s3.amazonaws.com")
    error_message = "log buckets must allow S3 log delivery"
  }
}
