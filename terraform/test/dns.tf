# Public DNS Zone - test
resource "google_dns_managed_zone" "test_public" {
    name        = "test-public"
    dns_name    = "test-public.example.com."
    description = "Public DNS zone for test environment"
    visibility  = "public"
    project     = var.project_id
}

# Private DNS Zone - test
resource "google_dns_managed_zone" "private" {
    name        = "test-private"
    dns_name    = "test-private.example.com."
    description = "Private DNS zone for test environment"
    visibility  = "private"
    project     = var.project_id

    private_visibility_config {
        networks {
            network_url = module.vpc.network_id
        }
    }
}

# TLS Certificate
resource "google_certificate_manager_certificate" "test_public_wildcard" {
    name    = "test-public-wildcard"
    project = var.project_id

    managed {
        domains = [
            "*.test-public.example.com",
            "test-public.example.com",            
        ]
        dns_authorizations  = [google_certificate_manager_dns_authorization.test_public.id]
    }
}

resource "google_certificate_manager_dns_authorization" "test_public" {
    name    = "test-public-dns-auth"
    project = var.project_id
    domain  = "test-public.example.com"
}

# Certificate Map for LoadBalancer
resource "google_certificate_manager_certificate_map" "test_public" {
    name    = "test-public-cert-map"
    project = var.project_id
}

resource "google_certificate_manager_certificate_map_entry" "test_public" {
    name            = "test-public-cert-entry"
    project         = var.project_id
    map             = google_certificate_manager_certificate_map.test_public.name
    certificates    = [google_certificate_manager_certificate.test_public_wildcard.id]
    hostname        = "*.test-public.example.com"
}

# Workload Identity SA for ExternalDNS
resource "google_service_account" "external_dns" {
    account_id   = "external-dns-test"
    display_name = "External DNS Test"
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