terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  # Autenticação via AWS_PROFILE, SSO ou variáveis de ambiente.
  # Nunca coloque chaves no tfvars.
  profile = var.aws_profile != "" ? var.aws_profile : null
}
