# Public DNS Zone - prod
resource "google_dns_managed_zone" "prod_public" {
    name        = "prod-public"
    dns_name    = "prod-public.example.com."
    description = "Public DNS zone for prod environment"
    visibility  = "public"
    project     = var.project_id
}

# Private DNS Zone - prod
resource "google_dns_managed_zone" "private" {
    name        = "prod-private"
    dns_name    = "prod-private.example.com."
    description = "Private DNS zone for prod environment"
    visibility  = "private"
    project     = var.project_id

    private_visibility_config {
        networks {
            network_url = module.vpc.network_id
        }
    }
}

# TLS Certificate
resource "google_certificate_manager_certificate" "prod_public_wildcard" {
    name    = "prod-public-wildcard"
    project = var.project_id

    managed {
        domains = [
            "*.prod-public.example.com",
            "prod-public.example.com",            
        ]
        dns_authorizations  = [google_certificate_manager_dns_authorization.prod_public.id]
    }
}

resource "google_certificate_manager_dns_authorization" "prod_public" {
    name    = "prod-public-dns-auth"
    project = var.project_id
    domain  = "prod-public.example.com"
}

# Certificate Map for LoadBalancer
resource "google_certificate_manager_certificate_map" "prod_public" {
    name    = "prod-public-cert-map"
    project = var.project_id
}

resource "google_certificate_manager_certificate_map_entry" "prod_public" {
    name            = "prod-public-cert-entry"
    project         = var.project_id
    map             = google_certificate_manager_certificate_map.prod_public.name
    certificates    = [google_certificate_manager_certificate.prod_public_wildcard.id]
    hostname        = "*.prod-public.example.com"
}

# Workload Identity SA for ExternalDNS
resource "google_service_account" "external_dns" {
    account_id   = "external-dns-prod"
    display_name = "External DNS prod"
    project      = var.project_id
}

resource "google_project_iam_member" "external_dns_dns_admin" {
    project = var.project_id
    role    = "roles/dns.admin"
    member  = "serviceAccount:${google_service_account.external_dns.email}"
}

resource "google_service_account_iam_member" "external_dns_wi" {
    service_account_id = google_service_account.external_dns.name
    role               = "roles/iam.workloadIdentityUser"
    member             = "serviceAccount:${var.project_id}.svc.id.goog[external-dns/external-dns]"
}