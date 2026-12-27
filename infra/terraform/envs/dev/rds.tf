# Managed PostgreSQL replaces the in-cluster StatefulSet used in the lab:
# backups, patching and (optionally) Multi-AZ failover are handled by AWS.

resource "aws_security_group" "db" {
  name        = "${local.name}-db"
  description = "PostgreSQL access from EKS worker nodes only"
  vpc_id      = module.vpc.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "db_from_nodes" {
  security_group_id            = aws_security_group.db.id
  referenced_security_group_id = module.eks.node_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  description                  = "PostgreSQL from EKS nodes"
}

module "db" {
  source  = "terraform-aws-modules/rds/aws"
  version = "~> 6.0"

  identifier = local.name

  engine               = "postgres"
  engine_version       = "16"
  family               = "postgres16"
  major_engine_version = "16"
  instance_class       = var.db_instance_class

  allocated_storage = 20
  storage_encrypted = true

  db_name  = "ticketrush"
  username = "ticketrush"
  port     = 5432

  # RDS generates the password and stores it in AWS Secrets Manager.
  # Nothing secret ends up in Terraform variables or in Git.
  manage_master_user_password = true

  multi_az               = var.db_multi_az
  db_subnet_group_name   = module.vpc.database_subnet_group_name
  vpc_security_group_ids = [aws_security_group.db.id]

  backup_retention_period = 1
  skip_final_snapshot     = true  # dev only: allows a clean `terraform destroy`
  deletion_protection     = false # dev only
}
