data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  name = "${var.project}-${var.environment}"
  azs  = slice(data.aws_availability_zones.available.names, 0, 3)
}

# 3 AZs x (public, private, database) subnets.
# - public:   load balancers, NAT gateway
# - private:  EKS worker nodes (no public IP)
# - database: RDS, reachable only from inside the VPC
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name = local.name
  cidr = var.vpc_cidr
  azs  = local.azs

  public_subnets   = [for i, _ in local.azs : cidrsubnet(var.vpc_cidr, 8, i)]
  private_subnets  = [for i, _ in local.azs : cidrsubnet(var.vpc_cidr, 4, i + 1)]
  database_subnets = [for i, _ in local.azs : cidrsubnet(var.vpc_cidr, 8, i + 100)]

  create_database_subnet_group = true

  # One NAT gateway instead of one per AZ: ~1/3 of the cost, but a single point of
  # failure for outbound traffic. Acceptable for dev; use one per AZ in prod.
  enable_nat_gateway = true
  single_nat_gateway = true

  enable_dns_hostnames = true

  # Tags the AWS Load Balancer Controller uses to discover subnets.
  public_subnet_tags = {
    "kubernetes.io/role/elb" = 1
  }
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = 1
  }
}
