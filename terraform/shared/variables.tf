variable "project_id" {
    description = "GCP project ID for shared resources"
    type        = string
    default     = "voyager-shared-487719"
}

variable "region" {
    description = "GCP region"
    type        = string
    default     = "europe-west1"
}

variable "test_gke_sa_email" {
    description = "Email of the GKE node service account in the test project (set after test GKE cluster is created)"
    type        = string
    default     = ""
}

variable "prod_gke_sa_email" {
    description = "Email of the GKE node service account in the prod project (set after prod GKE cluster is created)"
    type        = string
    default     = ""
}

