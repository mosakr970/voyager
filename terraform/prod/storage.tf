resource "google_storage_bucket" "logs" {
    name        = "voyager-prod-logs-487719"
    location    = var.region
    project     = var.project_id

    storage_class               = "STANDARD"
    uniform_bucket_level_access = true

    versioning {
        enabled = true
    }

    lifecycle_rule {
        condition {
            age = 7         # Delete logs after 7 days 
        }
        action {
            type = "Delete"
        }
    }

    soft_delete_policy {
        retention_duration_seconds = 604800  # 7 days (minimum allowed)
    }
}

# Workload Identity SA for Loki to write logs
resource "google_service_account" "loki" {
    account_id = "loki-prod"
    display_name = "Loki prod"
    project     = var.project_id
}

resource "google_storage_bucket_iam_member" "loki_writer" {
    bucket  = google_storage_bucket.logs.name
    role    = "roles/storage.objectUser"
    member  = "serviceAccount:${google_service_account.loki.email}"
}

resource "google_service_account_iam_member" "loki_wi" {
    service_account_id  = google_service_account.loki.name
    role                = "roles/iam.workloadIdentityUser"
    member              = "serviceAccount:${var.project_id}.svc.id.goog[monitoring/loki]"
}