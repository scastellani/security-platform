# Secure-by-default S3 bucket (#22, ADR 0011). Callers choose a name and where access logs go; everything else is
# the safe default with no switch to turn it off: no public access, no ACLs, TLS only, versioned, logged,
# encrypted with a customer-managed key (data buckets).
locals {
  is_data = var.kind == "data"
  # Built from the name, not the bucket resource's `arn` attribute: the policy is then known at plan time, so
  # policy-as-code on the plan (#23, policy/terraform) can read it. One using the real ARN is unknown until apply.
  bucket_arn = "arn:aws:s3:::${var.name}"
}

# AWS-0089 (no access logging) fires only for kind = "access-logs": a log bucket can't log to itself. Data buckets
# can't skip logging: var.access_log_bucket's validation refuses it, and tests/defaults.tftest.hcl proves that.
# trivy:ignore:AWS-0089
resource "aws_s3_bucket" "this" {
  bucket = var.name
  tags   = merge(var.tags, { managed-by = "s3-bucket-module", kind = var.kind })
}

resource "aws_s3_bucket_public_access_block" "this" {
  bucket                  = aws_s3_bucket.this.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ACLs off: access is decided by IAM and the bucket policy only.
resource "aws_s3_bucket_ownership_controls" "this" {
  bucket = aws_s3_bucket.this.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_versioning" "this" {
  bucket = aws_s3_bucket.this.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_kms_key" "this" {
  count                   = local.is_data ? 1 : 0
  description             = "S3 default encryption for ${var.name}"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AccountAdministersKeyViaIAM"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${var.account_id}:root" }
      Action    = "kms:*"
      Resource  = "*"
    }]
  })
}

# Server access logs can't be delivered to a bucket encrypted with SSE-KMS, so log buckets use SSE-S3 (ADR 0011).
resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  bucket = aws_s3_bucket.this.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = local.is_data ? "aws:kms" : "AES256"
      kms_master_key_id = local.is_data ? aws_kms_key.this[0].arn : null
    }
    bucket_key_enabled = local.is_data
  }
}

resource "aws_s3_bucket_logging" "this" {
  count         = local.is_data ? 1 : 0
  bucket        = aws_s3_bucket.this.id
  target_bucket = var.access_log_bucket
  target_prefix = "${var.name}/"
}

resource "aws_s3_bucket_policy" "this" {
  bucket = aws_s3_bucket.this.id
  # Applied after the access block, so a mistake here can never make the bucket public.
  depends_on = [aws_s3_bucket_public_access_block.this]
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [local.bucket_arn, "${local.bucket_arn}/*"]
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      }],
      local.is_data ? [] : [{
        Sid       = "S3ServerAccessLogDelivery"
        Effect    = "Allow"
        Principal = { Service = "logging.s3.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${local.bucket_arn}/*"
        Condition = { StringEquals = { "aws:SourceAccount" = var.account_id } }
      }]
    )
  })
}
