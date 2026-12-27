module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = local.name
  kubernetes_version = var.kubernetes_version

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  # Public API endpoint so kubectl works from a laptop, but only from the listed CIDRs
  # (Trivy AWS-0040/0041). Nodes reach the API over the private endpoint.
  endpoint_public_access       = true
  endpoint_public_access_cidrs = var.cluster_admin_cidrs
  endpoint_private_access      = true

  # The IAM identity running terraform becomes cluster admin (EKS access entries).
  enable_cluster_creator_admin_permissions = true

  # Core add-ons managed by EKS. vpc-cni gives pods real VPC IPs.
  addons = {
    coredns    = {}
    kube-proxy = {}
    vpc-cni = {
      before_compute = true
    }
    eks-pod-identity-agent = {
      before_compute = true
    }
    aws-ebs-csi-driver = {
      # PersistentVolumes backed by EBS (only needed if a workload uses PVCs on EKS).
      pod_identity_association = [{
        role_arn        = module.ebs_csi_pod_identity.iam_role_arn
        service_account = "ebs-csi-controller-sa"
      }]
    }
  }

  eks_managed_node_groups = {
    default = {
      instance_types = var.node_instance_types
      capacity_type  = var.node_capacity_type

      min_size     = 1
      max_size     = 4
      desired_size = var.node_desired_size
    }
  }
}

# IAM role for the EBS CSI driver via EKS Pod Identity (no static AWS keys in the cluster).
module "ebs_csi_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 2.0"

  name = "${local.name}-ebs-csi"

  attach_aws_ebs_csi_policy = true
}
