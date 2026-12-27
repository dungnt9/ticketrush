# Chicken-and-egg: the remote state backend must exist before any stack can use it.
# This stack is applied ONCE with local state, then never touched again.
#
# State locking uses S3 native lock files (use_lockfile = true, Terraform >= 1.10),
# so no DynamoDB table is needed.

resource "aws_s3_bucket" "state" {
  bucket = var.state_bucket_name

  # Losing the state file means Terraform forgets every resource it created.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled" # recover a previous state if a bad apply corrupts it
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256" # state contains secrets (e.g. generated passwords)
    }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket = aws_s3_bucket.state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
