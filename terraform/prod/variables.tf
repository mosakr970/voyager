variable "project_id" {
  default = "voyager-prod-487719"
}

variable "region" {
  default = "europe-west1"
}

variable "environment" {
  default = "prod"
}

variable "gke_zones" {
  default = ["europe-west1-b", "europe-west1-c", "europe-west1-d"]
}

variable "db_tier" {
  default = "db-custom-1-3840"
}

variable "db_availability_type" {
  default = "REGIONAL"  # HA
}

variable "use_spot_nodes" {
  default = false
}