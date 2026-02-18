terraform {
    required_version = ">= 1.5.0"

    required_providers {
        google = {
            source  = "hashicorp/google"
            version = "~> 5.0"
        }
        google-beta = {
            source  = "hashicorp/google-beta"
            version = "~> 5.0"
        }
        kubernetes = {
            source  = "hashicorp/kubernetes"
            version = "~> 2.0"
        }
        helm = {
            source  = "hashicorp/helm"
            version = "~> 2.0"
        }
        random = {
            source  = "hashicorp/random"
            version = "~> 3.0"
        }
    }

    backend "gcs" {
        bucket = "voyager-terraform-state-487719"
        prefix = "test"
    }
}

provider "google" {
    project = var.project_id
    region  = var.region
}

provider "google-beta" {
    project = var.project_id
    region  = var.region
}

data "google_client_config" "default" {}

provider "kubernetes" {
    host                   = "https://${module.gke.endpoint}"
    token                  = data.google_client_config.default.access_token
    cluster_ca_certificate = base64decode(module.gke.ca_certificate)
}

provider "helm" {
    kubernetes {
        host                   = "https://${module.gke.endpoint}"
        token                  = data.google_client_config.default.access_token
        cluster_ca_certificate = base64decode(module.gke.ca_certificate)
    }
}