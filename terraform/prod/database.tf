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

# Cloud SQL PostgreSQL - prod
resource "google_sql_database_instance" "main" {
    name                = "voyager-prod-db"
    project             = var.project_id
    region              = var.region
    database_version    = "POSTGRES_16"
    deletion_protection = false

    depends_on = [google_service_networking_connection.private_vpc_connection]

    settings {
        tier              = var.db_tier
        availability_type = var.db_availability_type

        location_preference {
            zone = "${var.region}-b"
        }

        ip_configuration {
            ipv4_enabled                                  = false  # Private IP only
            private_network                               = module.vpc.network_id
            enable_private_path_for_google_cloud_services = true
        }

        backup_configuration {
            enabled                        = true
            point_in_time_recovery_enabled = true
            start_time                     = "03:00"
            transaction_log_retention_days = 7
            backup_retention_settings {
                retained_backups = 30
                retention_unit   = "COUNT"
            }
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
    name         = "db.prod-private.example.com."
    type         = "A"
    ttl          = 300
    project      = var.project_id
    managed_zone = google_dns_managed_zone.private.name
    rrdatas      = [google_sql_database_instance.main.private_ip_address]
}
