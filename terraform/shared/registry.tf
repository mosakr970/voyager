# Create Artifact Registry repository for Docker image
resource "google_artifact_registry_repository" "docker" {
    location        = var.region
    repository_id   = "voyager"
    format          = "DOCKER"
    description     = "Docker images for Voyager project"

    cleanup_policies {
        id      = "keep-last-10"
        action  = "KEEP"
        most_recent_versions {
            keep_count = 10
        }
    }

    cleanup_policies {
        id = "delete-old-untagged"
        action = "DELETE"
        condition {
            older_than  = "604800s" # 7days
            tag_state   = "UNTAGGED"
        }
    }
}

# Create Artifact Registry repository for Helm charts (OCI)
resource "google_artifact_registry_repository" "helm" {
  location      = var.region
  repository_id = "voyager-helm"
  format        = "DOCKER"  # Helm OCI uses Docker format
  description   = "Helm charts for Voyager project"
}

# IAM: Allow test project GKE nodes to pull images
# Set var.test_gke_sa_email after the test GKE cluster is created
resource "google_artifact_registry_repository_iam_member" "test_reader" {
  count      = var.test_gke_sa_email != "" ? 1 : 0
  project    = var.project_id
  location   = var.region
  repository = google_artifact_registry_repository.docker.name
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${var.test_gke_sa_email}"
}

# IAM: Allow prod project GKE nodes to pull images
# Set var.prod_gke_sa_email after the prod GKE cluster is created
resource "google_artifact_registry_repository_iam_member" "prod_reader" {
  count      = var.prod_gke_sa_email != "" ? 1 : 0
  project    = var.project_id
  location   = var.region
  repository = google_artifact_registry_repository.docker.name
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${var.prod_gke_sa_email}"
}