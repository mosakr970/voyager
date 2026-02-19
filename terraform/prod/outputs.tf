output "gke_cluster_name" {
    description = "GKE cluster name"
    value       = module.gke.name
}

output "gke_cluster_endpoint" {
    description = "GKE cluster endpoint"
    value       = module.gke.endpoint
    sensitive   = true
}

output "gke_node_sa_email" {
    description = "GKE node service account email"
    value       = google_service_account.gke_nodes.email
}

output "dns_nameservers" {
    description = "Public DNS zone nameservers - point your domain registrar here"
    value       = google_dns_managed_zone.prod_public.name_servers
}

output "db_private_ip" {
    description = "Cloud SQL private IP address"
    value       = google_sql_database_instance.main.private_ip_address
    sensitive   = true
}

output "loki_gcs_bucket" {
    description = "GCS bucket name for Loki logs"
    value       = google_storage_bucket.logs.name
}

output "external_secrets_sa_email" {
    description = "External Secrets workload identity SA email"
    value       = google_service_account.external_secrets.email
}

output "loki_sa_email" {
    description = "Loki workload identity SA email"
    value       = google_service_account.loki.email
}

output "external_dns_sa_email" {
    description = "ExternalDNS workload identity SA email"
    value       = google_service_account.external_dns.email
}
