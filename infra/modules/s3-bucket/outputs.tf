output "id" {
  description = "Bucket name."
  value       = aws_s3_bucket.this.id
}

output "arn" {
  description = "Bucket ARN."
  value       = aws_s3_bucket.this.arn
}

output "kms_key_arn" {
  description = "Customer-managed key (data buckets only; null for access-log buckets)."
  value       = local.is_data ? aws_kms_key.this[0].arn : null
}
