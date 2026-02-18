variable "project_id" {
    description = "GCP project ID for the test environment"
    type        = string
    default     = "voyager-test-487719"
}

variable "region" {
    description = "GCP region"
    type        = string
    default     = "europe-west1"
}

variable "zone" {
    description = "GCP zone for zonal resources (single-zone test cluster)"
    type        = string
    default     = "europe-west1-b"
}