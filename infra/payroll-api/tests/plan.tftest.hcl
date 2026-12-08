# Plans the real composition against a mocked AWS provider (no credentials, nothing created). `terraform validate`
# alone isn't enough: it skips input validations such as "data buckets must log" (seen in #22). A plan runs them.
mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }
}

run "plans_with_secure_defaults" {
  command = apply

  assert {
    condition     = module.exports.kms_key_arn != null
    error_message = "exports bucket must be encrypted with its own KMS key"
  }
}
