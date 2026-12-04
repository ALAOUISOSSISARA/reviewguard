terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
  # Pas de bloc "backend" : l'état reste local (fichier ignoré par Git).
}

provider "aws" {
  region = "us-east-1"
  default_tags {
    tags = {
      Project   = "reviewguard"
      Owner     = "ALAOUISOSSISARA"
      ManagedBy = "terraform"
    }
  }
}