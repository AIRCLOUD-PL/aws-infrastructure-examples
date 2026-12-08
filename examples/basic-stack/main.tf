# Basic stack example: VPC + private RDS + Secrets Manager + IAM
#
# Composes four real AIRCLOUD-PL modules into one stack with genuine dependencies:
#   - aws-vpc-module             -> VPC with public and private subnets across two
#                                   Availability Zones, plus a NAT Gateway
#   - aws-rds-module              -> RDS instance placed in the VPC's private
#                                    subnets, reachable only from inside the VPC
#   - aws-secrets-manager-module -> secret holding the master password that
#                                   aws-rds-module generated for the instance
#   - aws-iam-module              -> IAM role whose policy grants read access to
#                                    exactly that secret
#
# Why this composition and not another: a private database is the one resource in
# this catalog that genuinely needs a network AND a generated credential AND an
# access grant to be usable end to end, so it exercises every kind of dependency a
# real stack has, not just a chain of resource IDs:
#   - resource dependency:    rds.subnet_ids / vpc_security_group_ids -> the vpc
#     module's private_subnet_ids and the security group created alongside it
#   - generated-value dependency: the secret's value is aws-rds-module's own
#     generated_password output, so the password that lands in Secrets Manager is
#     the one that actually works against the database that actually exists -
#     never a literal typed into the example.
#   - access dependency: the IAM role's inline policy names the secret's own ARN
#     (from aws-secrets-manager-module's output) as its Resource, so the role can
#     read exactly that one secret and nothing else.
#
# The aws_security_group resource is a plain provider resource, not a catalog
# module: this catalog has no "security group" module of its own (not a resource
# family worth its own repo), but aws-rds-module explicitly does not create
# security groups and expects the caller to supply IDs - so the example wires one
# in directly, scoped to the vpc module's CIDR.

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "eu-west-1"
}

module "vpc" {
  source = "git::https://github.com/AIRCLOUD-PL/aws-vpc-module.git?ref=v1.0.0"

  vpc_name       = "vpc-basic-stack-example"
  vpc_cidr_block = "10.20.0.0/16"

  public_subnets = {
    "public-a" = {
      cidr_block        = "10.20.0.0/24"
      availability_zone = "eu-west-1a"
    }
  }

  private_subnets = {
    "private-a" = {
      cidr_block        = "10.20.10.0/24"
      availability_zone = "eu-west-1a"
    }
    "private-b" = {
      cidr_block        = "10.20.11.0/24"
      availability_zone = "eu-west-1b"
    }
  }

  enable_nat_gateway = true

  tags = {
    Example = "basic-stack"
  }
}

resource "aws_security_group" "rds" {
  name_prefix = "basic-stack-example-rds-"
  description = "Allow Postgres from within the basic-stack-example VPC only"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description = "Postgres from within the VPC"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = ["10.20.0.0/16"]
  }

  egress {
    description = "Allow all egress"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Example = "basic-stack"
  }
}

module "rds" {
  source = "git::https://github.com/AIRCLOUD-PL/aws-rds-module.git?ref=v1.0.0"

  identifier     = "rds-basic-stack-example"
  engine         = "postgres"
  engine_version = "16.4"
  instance_class = "db.t3.micro"

  username = "appadmin"
  # password left unset -> the module generates one via random_password and
  # surfaces it through generated_password, picked up by the secret below.

  # In the private subnets of the vpc module above - no public access.
  subnet_ids             = values(module.vpc.private_subnet_ids)
  vpc_security_group_ids = [aws_security_group.rds.id]

  deletion_protection = false
  skip_final_snapshot = true

  tags = {
    Example = "basic-stack"
  }
}

module "secrets" {
  source = "git::https://github.com/AIRCLOUD-PL/aws-secrets-manager-module.git?ref=v1.0.0"

  secrets = {
    db_password = {
      name = "basic-stack-example/rds-master-password"
      # The actual master password aws-rds-module generated for this instance -
      # never a literal value typed into this file.
      secret_value            = module.rds.generated_password
      recovery_window_in_days = 7
    }
  }

  tags = {
    Example = "basic-stack"
  }
}

module "iam" {
  source = "git::https://github.com/AIRCLOUD-PL/aws-iam-module.git?ref=v1.0.0"

  roles = {
    app = {
      assume_role_principals = [
        {
          type        = "Service"
          identifiers = ["ec2.amazonaws.com"]
        }
      ]

      # Scoped to exactly the secret created above - the role's one real
      # permission is reading the password the database it runs against needs.
      inline_policy_json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          {
            Effect   = "Allow"
            Action   = "secretsmanager:GetSecretValue"
            Resource = module.secrets.secret_arns["db_password"]
          }
        ]
      })
    }
  }

  tags = {
    Example = "basic-stack"
  }
}

output "vpc_id" {
  description = "ID of the VPC"
  value       = module.vpc.vpc_id
}

output "private_subnet_ids" {
  description = "Map of private subnet names to IDs, used to place the RDS instance"
  value       = module.vpc.private_subnet_ids
}

output "rds_instance_endpoint" {
  description = "Connection endpoint of the RDS instance (host:port)"
  value       = module.rds.instance_endpoint
}

output "db_password_secret_arn" {
  description = "ARN of the Secrets Manager secret holding the generated RDS master password"
  value       = module.secrets.secret_arns["db_password"]
}

output "app_role_arn" {
  description = "ARN of the IAM role granted read access to the database password secret"
  value       = module.iam.role_arns["app"]
}
