# Generate random DB password
resource "random_password" "db_password" {
    length = 24
    special = false
}

# Store in Secret Manager
resource "google_secret_manager_secret" "db_password" {
    secret_id   = "voyager-prod-db-password"
    project     = var.project_id
    replication {
        auto {}
    }
}

resource "google_secret_manager_secret_version" "db_password" {
    secret      = google_secret_manager_secret.db_password.id
    secret_data = random_password.db_password.result
    lifecycle {
        ignore_changes = [secret_data]
    }
}

# Store DB username
resource "google_secret_manager_secret" "db_username" {
    secret_id   = "voyager-prod-db-username"
    project     = var.project_id
    replication {
        auto {}
    }
}

resource "google_secret_manager_secret_version" "db_username" {
    secret      = google_secret_manager_secret.db_username.id
    secret_data = "voyager"
    lifecycle {
        ignore_changes = [secret_data]
    }
}

# Workload Identity SA for external secrets
resource "google_service_account" "external_secrets" {
    account_id      = "external-secrets-prod"
    display_name    = "External Secret prod"
    project         = var.project_id
}

resource "google_project_iam_member" "external_secrets_accessor" {
    project = var.project_id
    role    = "roles/secretmanager.secretAccessor"
    member  = "serviceAccount:${google_service_account.external_secrets.email}"
}

# Workload Identity binding
resource "google_service_account_iam_member" "external_secrets_wi" {
    service_account_id  = google_service_account.external_secrets.name
    role                = "roles/iam.workloadIdentityUser"
    member              = "serviceAccount:${var.project_id}.svc.id.goog[external-secrets/external-secrets]"
}

# JWT signing key for the backend
resource "random_password" "jwt_key" {
    length  = 64
    special = false
}

resource "google_secret_manager_secret" "jwt_key" {
    secret_id = "voyager-prod-jwt-key"
    project   = var.project_id
    replication {
        auto {}
    }
}

resource "google_secret_manager_secret_version" "jwt_key" {
    secret      = google_secret_manager_secret.jwt_key.id
    secret_data = random_password.jwt_key.result
    lifecycle {
        ignore_changes = [secret_data]
    }
}