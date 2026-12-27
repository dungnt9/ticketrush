# Remote state in S3 (created by ../../bootstrap).
# Bucket name cannot be a variable here: pass it at init time instead:
#   terraform init -backend-config="bucket=<state_bucket_name>"
terraform {
  backend "s3" {
    key          = "ticketrush/dev/terraform.tfstate"
    region       = "ap-southeast-1"
    encrypt      = true
    use_lockfile = true # S3 native locking: two people cannot apply at the same time
  }
}
