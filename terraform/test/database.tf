# Private service networking for Cloud SQL
resource "google_compute_global_address" "private_sql_range" {
    name          = "private-sql-range"
    project       = var.project_id
    purpose       = "VPC_PEERING"
    address_type  = "INTERNAL"
    prefix_length = 16
    network       = module.vpc.network_id
}

resource "google_service_networking_connection" "private_vpc_connection" {
    network                 = module.vpc.network_id
    service                 = "servicenetworking.googleapis.com"
    reserved_peering_ranges = [google_compute_global_address.private_sql_range.name]
}

# Cloud SQL PostgreSQL - Test
resource "google_sql_database_instance" "main" {
    name                = "voyager-test-db"
    project             = var.project_id
    region              = var.region
    database_version    = "POSTGRES_16"
    deletion_protection = false

    depends_on = [google_service_networking_connection.private_vpc_connection]

    settings {
        tier              = "db-f1-micro"   # Smallest for test
        availability_type = "ZONAL"         # No HA for test

        location_preference {
            zone = "${var.region}-b"         # Pin to same zone as GKE nodes
        }

        ip_configuration {
            ipv4_enabled                                  = false  # Private IP only
            private_network                               = module.vpc.network_id
            enable_private_path_for_google_cloud_services = true
        }

        backup_configuration {
            enabled = false  # Disabled for test to save cost
        }

        maintenance_window {
            day  = 7  # Sunday
            hour = 3
        }

        disk_size       = 10  # Minimum 10GB
        disk_type       = "PD_SSD"
        disk_autoresize = false
    }
}

resource "google_sql_database" "voyager" {
    name     = "voyager"
    instance = google_sql_database_instance.main.name
    project  = var.project_id
}

resource "google_sql_user" "voyager" {
    name     = "voyager"
    instance = google_sql_database_instance.main.name
    project  = var.project_id
    password = random_password.db_password.result
}

# Private DNS record pointing to Cloud SQL private IP
resource "google_dns_record_set" "db_private" {
    name         = "db.test-private.example.com."
    type         = "A"
    ttl          = 300
    project      = var.project_id
    managed_zone = google_dns_managed_zone.private.name
    rrdatas      = [google_sql_database_instance.main.private_ip_address]
}
