# Voyager Project — Detailed Step-by-Step Roadmap

## Cloud Provider Analysis: Which Free Tier Works?

### The Honest Answer: None Fully Free — But GCP Comes Closest

This project requires **2 Kubernetes clusters**, **2 managed PostgreSQL databases**, **NAT gateways**, **load balancers**, **DNS zones**, and **6+ node pools**. No provider's permanent free tier covers this. Here's the breakdown:

---

### AWS Free Tier (12-month)
| Resource | Free Tier | Project Needs | Monthly Cost |
|---|---|---|---|
| EKS Control Plane | ❌ NOT free | 2 clusters | **~$146** ($0.10/hr × 2) |
| EC2 (worker nodes) | 750 hrs t3.micro (1 vCPU, 1GB) | 6+ node pools, needs e.g. t3.medium | **~$150-300** |
| NAT Gateway | ❌ NOT free | 2 NAT gateways | **~$65** |
| RDS PostgreSQL | 750 hrs db.t3.micro | 2 instances (1 HA) | **~$30-80** |
| ALB | 750 hrs free | 2+ load balancers | ~$0-20 |
| ECR | 500MB free | Images | ~$1 |
| Route 53 | ❌ $0.50/zone | 4+ zones | ~$2 |
| Secrets Manager | ❌ $0.40/secret | Several secrets | ~$2 |
| **Total** | | | **~$400-600/month** |

**Verdict:** ❌ Most expensive. No free K8s control plane. No general free credits for new accounts.

---

### Azure Free Tier (30-day $200 credit)
| Resource | Free Tier | Project Needs | Monthly Cost |
|---|---|---|---|
| AKS Control Plane | ✅ Free (standard tier is paid) | 2 clusters | **$0** (free tier) |
| VMs (worker nodes) | 750 hrs B1s (1 vCPU, 1GB) — too small | 6+ nodes | **~$100-200** |
| NAT Gateway | ❌ NOT free | 2 NAT gateways | **~$65** |
| Azure DB PostgreSQL | 750 hrs B1ms Flexible | 2 instances (1 HA) | **~$30-60** |
| Load Balancer | ❌ Standard LB is paid | 2+ LBs | **~$20** |
| Container Registry | ❌ Basic ~$5/month | Registry | **~$5** |
| DNS | ❌ $0.50/zone | 4+ zones | ~$2 |
| **Total** | | | **~$220-350/month** |

**Verdict:** ⚠️ $200 credit covers ~60-70% of 1 month. AKS free control plane helps, but B1s VMs are too small for K8s nodes.

---

### Google Cloud Free Tier ($300 credit for 90 days) ✅ RECOMMENDED
| Resource | Free Tier / Credits | Project Needs | Monthly Cost |
|---|---|---|---|
| GKE Control Plane | ✅ **1 zonal cluster FREE** | 2 clusters | **~$73** (1 free + 1 paid) |
| Compute Engine (nodes) | $300 credit covers e2-medium | 6+ node pools | **~$80-150** |
| NAT Gateway | $300 credit | 2 NAT gateways | **~$65** |
| Cloud SQL PostgreSQL | $300 credit | 2 instances (1 HA) | **~$30-60** |
| Load Balancer | $300 credit | 2+ LBs | **~$20** |
| Artifact Registry | 500MB free | Images | ~$1 |
| Cloud DNS | $0.20/zone | 4+ zones | ~$1 |
| Secret Manager | 6 secret versions free | Several secrets | ~$0 |
| **Total** | | | **~$270-370/month** |

**With $300 credits: You pay $0 for month 1 and likely month 2 as well.**

---

### 🏆 Recommendation: **Google Cloud Platform (GCP)**

| Factor | AWS | Azure | GCP |
|---|---|---|---|
| Free credits | ❌ None | $200 / 30 days | **$300 / 90 days** |
| Free K8s control plane | ❌ | ✅ (basic) | ✅ **(1 zonal free)** |
| Free DB | ✅ (750hrs micro) | ✅ (750hrs micro) | ❌ (but credits) |
| Terraform modules | Excellent | Good | **Excellent** |
| Overall 1-month cost | ~$400-600 | ~$220-350 | **~$0 (credits cover it)** |
| Complexity | High (IAM is complex) | Medium | **Low-Medium** |

**Choose GCP because:**
1. **$300 free credits** cover the full project for 1-2 months
2. **1 free zonal GKE cluster** (use this for test → save ~$73/month)
3. Excellent Terraform module ecosystem (`google_container_cluster`, etc.)
4. Simpler IAM model (projects = natural account separation)
5. Good Cloud SQL, Secret Manager, Cloud DNS integration
6. GKE has native integration with Workload Identity (simplifies External Secrets, External DNS)

---

## Cost-Optimization Strategy for GCP

| Strategy | Savings |
|---|---|
| Test cluster: zonal (free control plane) | ~$73/month |
| Test cluster: e2-small nodes (2 vCPU, 2GB) | ~40% vs e2-medium |
| Test DB: no HA, db-f1-micro | ~$7/month vs $30 |
| Prod DB: HA db-custom-1-3840 (smallest HA) | ~$50/month |
| Preemptible/Spot nodes for test | ~60-80% savings |
| Destroy test infra nightly (CI script) | ~70% savings |
| Lifecycle policies on Artifact Registry | Prevents storage bloat |
| Single NAT gateway per VPC | Saves $32/month vs multiple |

**Estimated monthly with optimizations: ~$150-200 (well within $300 credit)**

---
---

# DETAILED STEP-BY-STEP ROADMAP

## Prerequisites Checklist
- [ ] Google account (personal Gmail works)
- [ ] Credit/debit card (for GCP activation — won't be charged within free credits)
- [ ] Domain name purchased (e.g., from Namecheap, Cloudflare, Google Domains — ~$10/year)
- [ ] GitLab account (gitlab.com — free tier)
- [ ] Local tools installed: `gcloud`, `terraform`, `kubectl`, `helm`, `argocd` CLI
- [ ] SSH key generated for Git operations

---

## DAY 1: Landing Zone + Repository Setup

### Step 1.1 — Create GCP Organization Structure (Manual — Cloud Console)

**Time: ~1 hour**

1. **Go to** [console.cloud.google.com](https://console.cloud.google.com)
2. **Activate Free Trial** → Confirm $300 credit is applied
3. **Create 3 GCP Projects:**

   | Project Name | Project ID | Purpose |
   |---|---|---|
   | `voyager-shared` | `voyager-shared-487719` | Container registry, (optional) GitLab |
   | `voyager-test` | `voyager-test-487719` | Test environment |
   | `voyager-prod` | `voyager-prod-487719` | Production environment |

4. **For each project, enable these APIs:**
   ```
   gcloud services enable \
     compute.googleapis.com \
     container.googleapis.com \
     sqladmin.googleapis.com \
     dns.googleapis.com \
     secretmanager.googleapis.com \
     artifactregistry.googleapis.com \
     cloudresourcemanager.googleapis.com \
     iam.googleapis.com \
     certificatemanager.googleapis.com \
     monitoring.googleapis.com \
     logging.googleapis.com \
     --project=PROJECT_ID
   ```

5. **Choose Region:** `europe-west1` (Belgium) — good balance of pricing and services

### Step 1.2 — IAM & Security Baseline (Manual — Cloud Console)

**Time: ~30 minutes**

1. **Create Admin Service Account** (for Terraform):
   ```bash
   # For each project
   gcloud iam service-accounts create terraform-admin \
     --display-name="Terraform Admin" \
     --project=voyager-shared-487719

   # Grant required roles (least privilege)
   gcloud projects add-iam-policy-binding voyager-shared-487719 \
     --member="serviceAccount:terraform-admin@voyager-shared-487719.iam.gserviceaccount.com" \
     --role="roles/editor"
   ```

2. **Enable MFA** for your Google account:
   - Go to [myaccount.google.com/security](https://myaccount.google.com/security)
   - Enable 2-Step Verification

3. **NEVER use the owner account for daily operations** — always use service accounts or impersonation

4. **Create key for service account** (store securely, add to `.gitignore`):
   ```bash
   gcloud iam service-accounts keys create ./keys/terraform-sa-key.json \
     --iam-account=terraform-admin@voyager-shared-487719.iam.gserviceaccount.com
   ```

### Step 1.3 — Billing Alerts (Manual — Cloud Console)

**Time: ~15 minutes**

1. Go to **Billing → Budgets & alerts**
2. Create budget for the billing account:
   - **Amount:** $300 (total free credit)
   - **Thresholds:** 25% ($75), 50% ($150), 75% ($225)
   - **Notifications:** Email + (optional) Pub/Sub webhook

### Step 1.4 — Terraform State Bucket (Manual — gcloud CLI)

**Time: ~10 minutes**

```bash
# Create bucket for Terraform state in shared project
gsutil mb -p voyager-shared-487719 -l europe-west1 -b on \
  gs://voyager-terraform-state-487719/

# Enable versioning
gsutil versioning set on gs://voyager-terraform-state-487719/
```

### Step 1.5 — GitLab Repository Setup

**Time: ~30 minutes**

1. **Create GitLab project:** `voyager` (private repo)
2. **Clone and set up monorepo structure:**

```bash
mkdir voyager && cd voyager
git init

# Create directory structure
mkdir -p terraform/{shared,test,prod}
mkdir -p argocd/{test,prod}/applications/templates
mkdir -p sample-app/{backend/helm,frontend/helm}
mkdir -p charts
mkdir -p scripts

# Create initial files
touch .gitlab-ci.yml
touch terraform/shared/{main.tf,variables.tf,outputs.tf,providers.tf,registry.tf}
touch terraform/test/{main.tf,variables.tf,outputs.tf,providers.tf,vpc.tf,dns.tf,gke.tf,helm.tf,database.tf,secrets.tf,storage.tf}
touch terraform/prod/{main.tf,variables.tf,outputs.tf,providers.tf,vpc.tf,dns.tf,gke.tf,helm.tf,database.tf,secrets.tf,storage.tf}

# Create .gitignore
cat > .gitignore << 'EOF'
*.tfstate
*.tfstate.*
.terraform/
*.tfvars
keys/
*.json
!package.json
!Chart.yaml
.env
.env.*
EOF

git add .
git commit -m "Initial monorepo structure"
git remote add origin git@gitlab.com:YOUR_USERNAME/voyager.git
git push -u origin main
```

**Final repository structure:**
```
voyager/
├── .gitlab-ci.yml
├── .gitignore
├── README.md
├── terraform/
│   ├── shared/          # Container registry, IAM
│   │   ├── main.tf
│   │   ├── providers.tf
│   │   ├── variables.tf
│   │   ├── outputs.tf
│   │   └── registry.tf
│   ├── test/            # VPC, GKE, DB, DNS for test
│   │   ├── main.tf
│   │   ├── providers.tf
│   │   ├── variables.tf
│   │   ├── outputs.tf
│   │   ├── vpc.tf
│   │   ├── gke.tf
│   │   ├── dns.tf
│   │   ├── database.tf
│   │   ├── secrets.tf
│   │   ├── storage.tf
│   │   └── helm.tf      # ONLY ArgoCD
│   └── prod/            # Same files, different variables
│       ├── ... (same as test)
│       └── ...
├── argocd/
│   ├── test/
│   │   └── applications/
│   │       ├── Chart.yaml
│   │       ├── values.yaml
│   │       ├── values-external-dns.yaml
│   │       ├── values-external-secrets.yaml
│   │       ├── values-prometheus.yaml
│   │       ├── values-grafana.yaml
│   │       ├── values-loki.yaml
│   │       ├── values-promtail.yaml
│   │       ├── values-postgres-exporter.yaml
│   │       ├── values-backend.yaml
│   │       ├── values-frontend.yaml
│   │       └── templates/
│   │           ├── external-dns.yaml
│   │           ├── external-secrets.yaml
│   │           ├── prometheus.yaml
│   │           ├── grafana.yaml
│   │           ├── loki.yaml
│   │           ├── promtail.yaml
│   │           ├── postgres-exporter.yaml
│   │           ├── backend.yaml
│   │           └── frontend.yaml
│   └── prod/
│       └── applications/
│           ├── ... (same structure, different values)
│           └── ...
├── sample-app/
│   ├── backend/
│   │   ├── cmd/
│   │   ├── packages/
│   │   ├── Dockerfile
│   │   └── helm/
│   │       ├── Chart.yaml
│   │       ├── values.yaml          # defaults
│   │       ├── values-test.yaml
│   │       ├── values-prod.yaml
│   │       └── templates/
│   │           ├── deployment.yaml
│   │           ├── service.yaml
│   │           ├── ingress.yaml      # or httproute.yaml
│   │           ├── external-secret.yaml
│   │           └── _helpers.tpl
│   └── frontend/
│       ├── src/
│       ├── Dockerfile
│       └── helm/
│           ├── Chart.yaml
│           ├── values.yaml
│           ├── values-test.yaml
│           ├── values-prod.yaml
│           └── templates/
│               ├── deployment.yaml
│               ├── service.yaml
│               ├── ingress.yaml
│               ├── configmap.yaml
│               └── _helpers.tpl
└── scripts/
    ├── setup.sh
    ├── cleanup.sh
    └── nuke-test.sh
```

### Day 1 Checklist
- [ ] 3 GCP projects created
- [ ] APIs enabled
- [ ] Admin service account created
- [ ] MFA enabled
- [ ] Billing alerts set (25/50/75%)
- [ ] Terraform state bucket created
- [ ] GitLab repo created with monorepo structure
- [ ] Domain name registered

---

## DAY 2: Shared Account Infrastructure (Terraform)

### Step 2.1 — Terraform Provider Configuration for Shared Account

**Time: ~15 minutes**

**File: `terraform/shared/providers.tf`**
```hcl
terraform {
  required_version = ">= 1.5.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }

  backend "gcs" {
    bucket = "voyager-terraform-state-487719"
    prefix = "shared"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
```

**File: `terraform/shared/variables.tf`**
```hcl
variable "project_id" {
  description = "GCP project ID for shared resources"
  type        = string
  default     = "voyager-shared-487719"
}

variable "region" {
  description = "GCP region"
  type        = string
  default     = "europe-west1"
}
```

### Step 2.2 — Artifact Registry (Container Registry)

**Time: ~30 minutes**

**File: `terraform/shared/registry.tf`**
```hcl
# Create Artifact Registry repository for Docker images
resource "google_artifact_registry_repository" "docker" {
  location      = var.region
  repository_id = "voyager-docker"
  format        = "DOCKER"
  description   = "Docker images for Voyager project"

  cleanup_policies {
    id     = "keep-last-10"
    action = "KEEP"
    most_recent_versions {
      keep_count = 10
    }
  }

  cleanup_policies {
    id     = "delete-old-untagged"
    action = "DELETE"
    condition {
      older_than = "604800s"  # 7 days
      tag_state  = "UNTAGGED"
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
resource "google_artifact_registry_repository_iam_member" "test_reader" {
  project    = var.project_id
  location   = var.region
  repository = google_artifact_registry_repository.docker.name
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${var.test_gke_sa_email}"
}

# IAM: Allow prod project GKE nodes to pull images
resource "google_artifact_registry_repository_iam_member" "prod_reader" {
  project    = var.project_id
  location   = var.region
  repository = google_artifact_registry_repository.docker.name
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${var.prod_gke_sa_email}"
}
```

### Step 2.3 — Apply Shared Infrastructure

```bash
cd terraform/shared
terraform init
terraform plan -out=plan.tfplan
terraform apply plan.tfplan
```

### Day 2 Checklist
- [ ] Artifact Registry for Docker images created
- [ ] Artifact Registry for Helm charts (OCI) created
- [ ] IAM cross-project access configured
- [ ] Lifecycle cleanup policies set
- [ ] `terraform apply` successful

---

## DAY 3: Network Foundation + Test Kubernetes Cluster

### Step 3.1 — VPC & Network (Terraform for test)

**Time: ~1 hour**

**File: `terraform/test/vpc.tf`**
```hcl
# Use Google's VPC module for simplicity
module "vpc" {
  source  = "terraform-google-modules/network/google"
  version = "~> 9.0"

  project_id   = var.project_id
  network_name = "voyager-test-vpc"
  routing_mode = "REGIONAL"

  subnets = [
    {
      subnet_name           = "gke-subnet"
      subnet_ip             = "10.0.0.0/20"        # 4,096 IPs for nodes
      subnet_region         = var.region
      subnet_private_access = true
    }
  ]

  secondary_ranges = {
    gke-subnet = [
      {
        range_name    = "pods"
        ip_cidr_range = "10.4.0.0/14"            # 262,144 IPs for pods
      },
      {
        range_name    = "services"
        ip_cidr_range = "10.8.0.0/20"            # 4,096 IPs for services
      },
    ]
  }
}

# NAT Gateway
module "cloud_nat" {
  source  = "terraform-google-modules/cloud-nat/google"
  version = "~> 5.0"

  project_id    = var.project_id
  region        = var.region
  router        = "voyager-test-router"
  network       = module.vpc.network_id
  create_router = true

  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}

# Firewall rules
resource "google_compute_firewall" "allow_internal" {
  name    = "voyager-test-allow-internal"
  network = module.vpc.network_name
  project = var.project_id

  allow {
    protocol = "tcp"
    ports    = ["0-65535"]
  }
  allow {
    protocol = "udp"
    ports    = ["0-65535"]
  }
  allow {
    protocol = "icmp"
  }

  source_ranges = ["10.0.0.0/8"]
}

resource "google_compute_firewall" "allow_health_checks" {
  name    = "voyager-test-allow-health-checks"
  network = module.vpc.network_name
  project = var.project_id

  allow {
    protocol = "tcp"
  }

  source_ranges = [
    "130.211.0.0/22",   # Google health check ranges
    "35.191.0.0/16",
  ]
}
```

### Step 3.2 — GKE Cluster (Test — Single Zone, Free Control Plane)

**Time: ~1.5 hours**

**File: `terraform/test/gke.tf`**
```hcl
# GKE Cluster — Test (Zonal = FREE control plane)
module "gke" {
  source  = "terraform-google-modules/kubernetes-engine/google//modules/private-cluster"
  version = "~> 33.0"

  project_id = var.project_id
  name       = "voyager-test"
  region     = var.region
  zones      = ["${var.region}-b"]  # Single zone for cost savings

  network           = module.vpc.network_name
  subnetwork        = module.vpc.subnets_names[0]
  ip_range_pods     = "pods"
  ip_range_services = "services"

  # Private cluster settings
  enable_private_nodes    = true
  enable_private_endpoint = false       # Allow kubectl from outside (via auth networks)
  master_ipv4_cidr_block  = "172.16.0.0/28"

  # Master authorized networks (restrict API access)
  master_authorized_networks = [
    {
      cidr_block   = "YOUR_IP/32"     # Your IP for kubectl access
      display_name = "Admin"
    }
  ]

  # Node pools
  remove_default_node_pool = true

  node_pools = [
    {
      name               = "main"
      machine_type       = "e2-medium"    # 2 vCPU, 4GB — good for app
      min_count          = 1
      max_count          = 3
      initial_node_count = 1
      disk_size_gb       = 30
      disk_type          = "pd-standard"
      spot               = true           # SPOT instances for cost savings
      auto_repair        = true
      auto_upgrade       = true
    },
    {
      name               = "monitoring"
      machine_type       = "e2-medium"
      min_count          = 1
      max_count          = 2
      initial_node_count = 1
      disk_size_gb       = 30
      disk_type          = "pd-standard"
      spot               = true
      auto_repair        = true
      auto_upgrade       = true
    },
    {
      name               = "tools"
      machine_type       = "e2-small"    # 2 vCPU, 2GB — sufficient for ArgoCD/ExternalDNS
      min_count          = 1
      max_count          = 2
      initial_node_count = 1
      disk_size_gb       = 20
      disk_type          = "pd-standard"
      spot               = true
      auto_repair        = true
      auto_upgrade       = true
    },
  ]

  node_pools_labels = {
    main       = { "pool" = "main" }
    monitoring = { "pool" = "monitoring" }
    tools      = { "pool" = "tools" }
  }

  node_pools_taints = {
    monitoring = [
      {
        key    = "dedicated"
        value  = "monitoring"
        effect = "NO_SCHEDULE"
      }
    ]
    tools = [
      {
        key    = "dedicated"
        value  = "tools"
        effect = "NO_SCHEDULE"
      }
    ]
  }

  # Workload Identity (critical for External Secrets, External DNS)
  identity_namespace = "${var.project_id}.svc.id.goog"
}

# Service Account for GKE nodes
resource "google_service_account" "gke_nodes" {
  account_id   = "gke-nodes-test"
  display_name = "GKE Nodes Test"
  project      = var.project_id
}

# Grant minimum permissions to node SA
resource "google_project_iam_member" "gke_node_roles" {
  for_each = toset([
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
    "roles/monitoring.viewer",
    "roles/stackdriver.resourceMetadata.writer",
    "roles/artifactregistry.reader",
  ])

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.gke_nodes.email}"
}
```

### Step 3.3 — Connect to Cluster

```bash
# Configure kubectl
gcloud container clusters get-credentials voyager-test \
  --zone europe-west1-b \
  --project voyager-test-487719

# Verify
kubectl get nodes
# Should see 3 nodes (one per pool)
```

### Step 3.4 — Apply Network + Cluster

```bash
cd terraform/test
terraform init
terraform plan -out=plan.tfplan
terraform apply plan.tfplan
# ⏱️ GKE cluster takes ~10-15 minutes to create
```

### Day 3 Checklist
- [ ] VPC created with correct CIDR ranges
- [ ] Subnets are private (no external IPs)
- [ ] NAT gateway operational
- [ ] Firewall rules configured
- [ ] GKE test cluster created (zonal, 3 node pools)
- [ ] Nodes are private (no public IPs)
- [ ] Node pools have correct labels and taints
- [ ] `kubectl get nodes` works
- [ ] Spot/preemptible instances enabled for cost savings

---

## DAY 4: DNS, Secrets, ArgoCD + Monitoring

### Step 4.1 — DNS Zones (Terraform)

**Time: ~30 minutes**

**File: `terraform/test/dns.tf`**
```hcl
# Public DNS Zone — test
resource "google_dns_managed_zone" "test_public" {
  name        = "test-public"
  dns_name    = "test-public.example.com."
  description = "Public DNS zone for test environment"
  visibility  = "public"
  project     = var.project_id
}

# Private DNS Zone — test
resource "google_dns_managed_zone" "test_private" {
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

# TLS Certificates (Google-managed)
resource "google_certificate_manager_certificate" "test_public_wildcard" {
  name    = "test-public-wildcard"
  project = var.project_id

  managed {
    domains = [
      "*.test-public.example.com",
      "test-public.example.com",
    ]
    dns_authorizations = [google_certificate_manager_dns_authorization.test_public.id]
  }
}

resource "google_certificate_manager_dns_authorization" "test_public" {
  name    = "test-public-dns-auth"
  project = var.project_id
  domain  = "test-public.example.com"
}

# Certificate Map for load balancer
resource "google_certificate_manager_certificate_map" "test_public" {
  name    = "test-public-cert-map"
  project = var.project_id
}

resource "google_certificate_manager_certificate_map_entry" "test_public" {
  name         = "test-public-cert-entry"
  project      = var.project_id
  map          = google_certificate_manager_certificate_map.test_public.name
  certificates = [google_certificate_manager_certificate.test_public_wildcard.id]
  hostname     = "*.test-public.example.com"
}
```

**Don't forget:** Point your domain's NS records at your registrar to Google Cloud DNS nameservers (shown in `terraform output`).

### Step 4.2 — Secret Manager + Database Credentials

**Time: ~20 minutes**

**File: `terraform/test/secrets.tf`**
```hcl
# Generate random DB password
resource "random_password" "db_password" {
  length  = 24
  special = false
}

# Store in Secret Manager
resource "google_secret_manager_secret" "db_password" {
  secret_id = "voyager-test-db-password"
  project   = var.project_id

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "db_password" {
  secret      = google_secret_manager_secret.db_password.id
  secret_data = random_password.db_password.result
}

# Store DB username
resource "google_secret_manager_secret" "db_username" {
  secret_id = "voyager-test-db-username"
  project   = var.project_id

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "db_username" {
  secret      = google_secret_manager_secret.db_username.id
  secret_data = "voyager"
}

# Workload Identity SA for External Secrets
resource "google_service_account" "external_secrets" {
  account_id   = "external-secrets-test"
  display_name = "External Secrets Test"
  project      = var.project_id
}

resource "google_project_iam_member" "external_secrets_accessor" {
  project = var.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${google_service_account.external_secrets.email}"
}

# Workload Identity binding
resource "google_service_account_iam_member" "external_secrets_wi" {
  service_account_id = google_service_account.external_secrets.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[external-secrets/external-secrets]"
}
```

### Step 4.3 — Storage Bucket for Logs

**Time: ~10 minutes**

**File: `terraform/test/storage.tf`**
```hcl
resource "google_storage_bucket" "logs" {
  name     = "voyager-test-logs-487719"
  location = var.region
  project  = var.project_id

  storage_class               = "STANDARD"
  uniform_bucket_level_access = true

  versioning {
    enabled = true
  }

  lifecycle_rule {
    condition {
      age = 7  # Delete logs after 7 days in test
    }
    action {
      type = "Delete"
    }
  }

  soft_delete_policy {
    retention_duration_seconds = 86400  # 1 day soft delete for test
  }
}

# Workload Identity SA for Loki to write logs
resource "google_service_account" "loki" {
  account_id   = "loki-test"
  display_name = "Loki Test"
  project      = var.project_id
}

resource "google_storage_bucket_iam_member" "loki_writer" {
  bucket = google_storage_bucket.logs.name
  role   = "roles/storage.objectUser"
  member = "serviceAccount:${google_service_account.loki.email}"
}

resource "google_service_account_iam_member" "loki_wi" {
  service_account_id = google_service_account.loki.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[monitoring/loki]"
}
```

### Step 4.4 — Install ArgoCD via Terraform Helm Provider

**Time: ~30 minutes**

**File: `terraform/test/helm.tf`**
```hcl
# This is the ONLY Helm chart installed via Terraform
# All other charts will be installed via ArgoCD

provider "helm" {
  kubernetes {
    host                   = "https://${module.gke.endpoint}"
    token                  = data.google_client_config.default.access_token
    cluster_ca_certificate = base64decode(module.gke.ca_certificate)
  }
}

data "google_client_config" "default" {}

resource "helm_release" "argocd" {
  name             = "argocd"
  namespace        = "argocd"
  create_namespace = true
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = "7.7.5"  # pin version

  values = [
    yamlencode({
      global = {
        nodeSelector = {
          pool = "tools"
        }
        tolerations = [
          {
            key      = "dedicated"
            value    = "tools"
            effect   = "NoSchedule"
            operator = "Equal"
          }
        ]
      }
      server = {
        service = {
          type = "LoadBalancer"
          annotations = {
            "networking.gke.io/load-balancer-type" = "Internal"
          }
        }
        extraArgs = ["--insecure"]  # TLS terminated at LB
      }
      configs = {
        params = {
          "server.insecure" = true
        }
      }
    })
  ]
}
```

### Step 4.5 — ArgoCD App-of-Apps Pattern

**Time: ~1 hour**

**File: `argocd/test/applications/Chart.yaml`**
```yaml
apiVersion: v2
name: voyager-test-apps
description: App of Apps for test environment
version: 1.0.0
type: application
```

**File: `argocd/test/applications/values.yaml`**
```yaml
spec:
  project: default
  source:
    repoURL: https://gitlab.com/YOUR_USERNAME/voyager.git
    targetRevision: main
  destination:
    server: https://kubernetes.default.svc
```

**Example template — File: `argocd/test/applications/templates/external-dns.yaml`**
```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: external-dns
  namespace: argocd
  finalizers:
    - resources-finalizer.argocd.argoproj.io
spec:
  project: default
  source:
    repoURL: https://kubernetes-sigs.github.io/external-dns/
    chart: external-dns
    targetRevision: "1.15.*"
    helm:
      valueFiles: []
      values: |
        provider: google
        google:
          project: voyager-test-487719
        domainFilters:
          - test-public.example.com
          - test-private.example.com
        policy: sync
        serviceAccount:
          annotations:
            iam.gke.io/gcp-service-account: external-dns-test@voyager-test-487719.iam.gserviceaccount.com
        nodeSelector:
          pool: tools
        tolerations:
          - key: dedicated
            value: tools
            effect: NoSchedule
  destination:
    server: https://kubernetes.default.svc
    namespace: external-dns
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
```

**Create similar templates for each application:**
- `external-secrets.yaml`
- `prometheus.yaml` (kube-prometheus-stack)
- `grafana.yaml`
- `loki.yaml`
- `promtail.yaml` (or alloy)
- `postgres-exporter.yaml`
- `backend.yaml`
- `frontend.yaml`

### Step 4.6 — Register App-of-Apps in ArgoCD

```bash
# Get ArgoCD admin password
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d

# Port-forward (if no LB yet)
kubectl port-forward svc/argocd-server -n argocd 8080:443

# Login
argocd login localhost:8080 --username admin --password <PASSWORD>

# Register the app-of-apps
argocd app create voyager-test-apps \
  --repo https://gitlab.com/YOUR_USERNAME/voyager.git \
  --path argocd/test/applications \
  --dest-server https://kubernetes.default.svc \
  --dest-namespace argocd \
  --sync-policy automated \
  --self-heal \
  --auto-prune

# Sync
argocd app sync voyager-test-apps
```

### Day 4 Checklist
- [ ] Public and private DNS zones created
- [ ] NS records pointed at registrar
- [ ] TLS certificates provisioned (Google-managed)
- [ ] Secrets stored in Secret Manager (DB credentials)
- [ ] Workload Identity SAs created (External Secrets, External DNS, Loki)
- [ ] Log storage bucket created with lifecycle policies
- [ ] ArgoCD installed via Terraform Helm provider
- [ ] ArgoCD accessible (port-forward or internal LB)
- [ ] App-of-Apps template created

---

## DAY 5: Database + External Secrets + External DNS

### Step 5.1 — Cloud SQL PostgreSQL (Terraform)

**Time: ~45 minutes (provisioning takes ~10-15 min)**

**File: `terraform/test/database.tf`**
```hcl
module "cloud_sql" {
  source  = "GoogleCloudPlatform/sql-db/google//modules/postgresql"
  version = "~> 22.0"

  project_id       = var.project_id
  name             = "voyager-test-db"
  database_version = "POSTGRES_17"
  region           = var.region
  zone             = "${var.region}-b"
  tier             = "db-f1-micro"      # Smallest (test only)

  # No HA for test (cost saving)
  availability_type = "ZONAL"

  # Network
  ip_configuration = {
    ipv4_enabled        = false       # No public IP!
    private_network     = module.vpc.network_id
    require_ssl         = true
    allocated_ip_range  = null
  }

  # Database
  db_name  = "voyager"
  user_name = "voyager"
  user_password = random_password.db_password.result

  # Backups
  backup_configuration = {
    enabled                        = true
    start_time                     = "03:00"
    point_in_time_recovery_enabled = true
    transaction_log_retention_days = 1     # Minimal for test
    retained_backups               = 7     # 7 daily backups for test
    retention_unit                 = "COUNT"
  }

  # Maintenance
  maintenance_window_day          = 7     # Sunday
  maintenance_window_hour         = 3
  maintenance_window_update_track = "stable"
}

# Private DNS record for DB
resource "google_dns_record_set" "db_private" {
  name         = "db.test-private.example.com."
  type         = "CNAME"
  ttl          = 300
  managed_zone = google_dns_managed_zone.test_private.name
  project      = var.project_id
  rrdatas      = [module.cloud_sql.private_ip_address]
}
```

### Step 5.2 — External Secrets ArgoCD App

Already defined in the app-of-apps templates. Key values:

**File: `argocd/test/applications/templates/external-secrets.yaml`**
```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: external-secrets
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://charts.external-secrets.io
    chart: external-secrets
    targetRevision: "0.10.*"
    helm:
      values: |
        serviceAccount:
          annotations:
            iam.gke.io/gcp-service-account: external-secrets-test@voyager-test-487719.iam.gserviceaccount.com
        nodeSelector:
          pool: tools
        tolerations:
          - key: dedicated
            value: tools
            effect: NoSchedule
        webhook:
          nodeSelector:
            pool: tools
          tolerations:
            - key: dedicated
              value: tools
              effect: NoSchedule
        certController:
          nodeSelector:
            pool: tools
          tolerations:
            - key: dedicated
              value: tools
              effect: NoSchedule
  destination:
    server: https://kubernetes.default.svc
    namespace: external-secrets
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
```

### Step 5.3 — ClusterSecretStore (applied after External Secrets is running)

Create a manifest in the ArgoCD app-of-apps or apply manually:

```yaml
apiVersion: external-secrets.io/v1beta1
kind: ClusterSecretStore
metadata:
  name: gcp-secret-manager
spec:
  provider:
    gcpsm:
      projectID: voyager-test-487719
      auth:
        workloadIdentity:
          clusterLocation: europe-west1-b
          clusterName: voyager-test
          clusterProjectID: voyager-test-487719
          serviceAccountRef:
            name: external-secrets
            namespace: external-secrets
```

### Step 5.4 — External DNS ArgoCD App

Already defined. Also create the Workload Identity SA in Terraform:

```hcl
# In terraform/test/dns.tf
resource "google_service_account" "external_dns" {
  account_id   = "external-dns-test"
  display_name = "External DNS Test"
  project      = var.project_id
}

resource "google_project_iam_member" "external_dns_admin" {
  project = var.project_id
  role    = "roles/dns.admin"
  member  = "serviceAccount:${google_service_account.external_dns.email}"
}

resource "google_service_account_iam_member" "external_dns_wi" {
  service_account_id = google_service_account.external_dns.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[external-dns/external-dns]"
}
```

### Day 5 Checklist
- [ ] Cloud SQL PostgreSQL created (no public IP)
- [ ] DB credentials stored in Secret Manager
- [ ] Private DNS record for DB created (`db.test-private.example.com`)
- [ ] Daily backups + PITR configured
- [ ] External Secrets deployed via ArgoCD
- [ ] ClusterSecretStore configured for GCP Secret Manager
- [ ] External DNS deployed via ArgoCD
- [ ] DNS record auto-creation verified

---

## DAY 6: Monitoring Stack + Sample Application

### Step 6.1 — Prometheus (kube-prometheus-stack) via ArgoCD

**Time: ~45 minutes**

**File: `argocd/test/applications/templates/prometheus.yaml`**
```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: kube-prometheus-stack
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://prometheus-community.github.io/helm-charts
    chart: kube-prometheus-stack
    targetRevision: "65.*"
    helm:
      values: |
        prometheus:
          prometheusSpec:
            nodeSelector:
              pool: monitoring
            tolerations:
              - key: dedicated
                value: monitoring
                effect: NoSchedule
            retention: 3d
            storageSpec:
              volumeClaimTemplate:
                spec:
                  accessModes: ["ReadWriteOnce"]
                  resources:
                    requests:
                      storage: 10Gi
        alertmanager:
          alertmanagerSpec:
            nodeSelector:
              pool: monitoring
            tolerations:
              - key: dedicated
                value: monitoring
                effect: NoSchedule
          config:
            route:
              receiver: discord
              group_by: ['alertname', 'namespace']
              group_wait: 30s
              group_interval: 5m
              repeat_interval: 4h
            receivers:
              - name: discord
                discord_configs:
                  - webhook_url: "https://discord.com/api/webhooks/YOUR_WEBHOOK"
                    title: '{{ "{{" }} .GroupLabels.alertname {{ "}}" }}'
                    message: '{{ "{{" }} range .Alerts {{ "}}" }}{{ "{{" }} .Annotations.summary {{ "}}" }}\n{{ "{{" }} end {{ "}}" }}'
        grafana:
          enabled: false  # We install Grafana separately for more control
        kubeStateMetrics:
          nodeSelector:
            pool: monitoring
          tolerations:
            - key: dedicated
              value: monitoring
              effect: NoSchedule
  destination:
    server: https://kubernetes.default.svc
    namespace: monitoring
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
      - ServerSideApply=true
```

### Step 6.2 — Prometheus Postgres Exporter

**File: `argocd/test/applications/templates/postgres-exporter.yaml`**
```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: postgres-exporter
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://prometheus-community.github.io/helm-charts
    chart: prometheus-postgres-exporter
    targetRevision: "6.*"
    helm:
      values: |
        config:
          datasource:
            host: db.test-private.example.com
            user: voyager
            password: ""  # Use existingSecret
            database: voyager
            sslmode: require
          datasourceSecret:
            name: voyager-db-credentials  # Created by External Secrets
            key: password
        serviceMonitor:
          enabled: true
          namespace: monitoring
        nodeSelector:
          pool: monitoring
        tolerations:
          - key: dedicated
            value: monitoring
            effect: NoSchedule
  destination:
    server: https://kubernetes.default.svc
    namespace: monitoring
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
```

### Step 6.3 — Loki

**File: `argocd/test/applications/templates/loki.yaml`**
```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: loki
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://grafana.github.io/helm-charts
    chart: loki
    targetRevision: "6.*"
    helm:
      values: |
        deploymentMode: SingleBinary
        loki:
          storage:
            type: gcs
            bucketNames:
              chunks: voyager-test-logs-487719
              ruler: voyager-test-logs-487719
            gcs:
              chunkBufferSize: 0
          auth_enabled: false
          commonConfig:
            replication_factor: 1
        singleBinary:
          replicas: 1
          nodeSelector:
            pool: monitoring
          tolerations:
            - key: dedicated
              value: monitoring
              effect: NoSchedule
        serviceAccount:
          annotations:
            iam.gke.io/gcp-service-account: loki-test@voyager-test-487719.iam.gserviceaccount.com
        backend:
          replicas: 0
        read:
          replicas: 0
        write:
          replicas: 0
        gateway:
          enabled: false
  destination:
    server: https://kubernetes.default.svc
    namespace: monitoring
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
```

### Step 6.4 — Promtail / Grafana Alloy

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: promtail
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://grafana.github.io/helm-charts
    chart: promtail
    targetRevision: "6.*"
    helm:
      values: |
        config:
          clients:
            - url: http://loki.monitoring.svc.cluster.local:3100/loki/api/v1/push
        tolerations:
          - operator: Exists  # Run on ALL nodes including monitoring/tools
  destination:
    server: https://kubernetes.default.svc
    namespace: monitoring
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
```

### Step 6.5 — Grafana

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: grafana
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://grafana.github.io/helm-charts
    chart: grafana
    targetRevision: "8.*"
    helm:
      values: |
        nodeSelector:
          pool: monitoring
        tolerations:
          - key: dedicated
            value: monitoring
            effect: NoSchedule
        service:
          type: LoadBalancer
          annotations:
            networking.gke.io/load-balancer-type: Internal
        datasources:
          datasources.yaml:
            apiVersion: 1
            datasources:
              - name: Prometheus
                type: prometheus
                url: http://kube-prometheus-stack-prometheus.monitoring.svc:9090
                isDefault: true
                access: proxy
              - name: Loki
                type: loki
                url: http://loki.monitoring.svc:3100
                access: proxy
              - name: Google Cloud Monitoring
                type: stackdriver
                access: proxy
                jsonData:
                  authenticationType: gce
        dashboardProviders:
          dashboardproviders.yaml:
            apiVersion: 1
            providers:
              - name: default
                orgId: 1
                folder: ''
                type: file
                disableDeletion: false
                editable: true
                options:
                  path: /var/lib/grafana/dashboards/default
        dashboards:
          default:
            kubernetes-cluster:
              gnetId: 6417
              revision: 1
              datasource: Prometheus
            kubernetes-pods:
              gnetId: 6336
              revision: 1
              datasource: Prometheus
            postgres:
              gnetId: 9628
              revision: 7
              datasource: Prometheus
        adminPassword: "CHANGE-ME-use-external-secret"
        persistence:
          enabled: true
          size: 5Gi
  destination:
    server: https://kubernetes.default.svc
    namespace: monitoring
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
```

### Step 6.6 — Deploy Sample Application Helm Charts

**Time: ~1 hour**

#### Backend Helm Chart

**File: `sample-app/backend/helm/Chart.yaml`**
```yaml
apiVersion: v2
name: voyager-backend
description: Voyager Sample Application Backend
type: application
version: 0.1.0
appVersion: "1.0.0"
```

**File: `sample-app/backend/helm/values.yaml`**
```yaml
replicaCount: 1

image:
  repository: europe-west1-docker.pkg.dev/voyager-shared-487719/voyager-docker/backend
  pullPolicy: IfNotPresent
  tag: "latest"

service:
  type: ClusterIP
  port: 8080

ingress:
  enabled: true
  className: ""
  annotations:
    kubernetes.io/ingress.class: "gce"
  hosts:
    - host: backend.test-public.example.com
      paths:
        - path: /
          pathType: Prefix

env:
  POSTGRES_DB: "voyager"
  POSTGRES_SERVER_HOST: "db.test-private.example.com"
  SERVER_PORT: ":8080"
  RUN_MIGRATION: "true"

externalSecret:
  enabled: true
  secretStore: gcp-secret-manager
  data:
    - secretKey: POSTGRES_USER
      remoteRef:
        key: voyager-test-db-username
    - secretKey: POSTGRES_PASSWORD
      remoteRef:
        key: voyager-test-db-password
    - secretKey: JWT_KEY
      remoteRef:
        key: voyager-test-jwt-key

nodeSelector:
  pool: main

resources:
  requests:
    cpu: "100m"
    memory: "128Mi"
  limits:
    cpu: "500m"
    memory: "256Mi"
```

**File: `sample-app/backend/helm/values-test.yaml`**
```yaml
replicaCount: 1

image:
  tag: "latest"

ingress:
  hosts:
    - host: backend.test-public.example.com
      paths:
        - path: /
          pathType: Prefix

env:
  POSTGRES_SERVER_HOST: "db.test-private.example.com"
  CLIENT_URL: "https://frontend.test-public.example.com"

externalSecret:
  data:
    - secretKey: POSTGRES_USER
      remoteRef:
        key: voyager-test-db-username
    - secretKey: POSTGRES_PASSWORD
      remoteRef:
        key: voyager-test-db-password
    - secretKey: JWT_KEY
      remoteRef:
        key: voyager-test-jwt-key
```

**File: `sample-app/backend/helm/values-prod.yaml`**
```yaml
replicaCount: 3

image:
  tag: "latest"

ingress:
  hosts:
    - host: backend.prod-public.example.com
      paths:
        - path: /
          pathType: Prefix

env:
  POSTGRES_SERVER_HOST: "db.prod-private.example.com"
  CLIENT_URL: "https://www.example.com"

externalSecret:
  data:
    - secretKey: POSTGRES_USER
      remoteRef:
        key: voyager-prod-db-username
    - secretKey: POSTGRES_PASSWORD
      remoteRef:
        key: voyager-prod-db-password
    - secretKey: JWT_KEY
      remoteRef:
        key: voyager-prod-jwt-key
```

**Backend Helm templates** need to include:
- `deployment.yaml` — with `envFrom` using ExternalSecret
- `service.yaml`
- `ingress.yaml` — for External DNS auto-creation
- `external-secret.yaml` — ExternalSecret CR
- `_helpers.tpl`

#### Frontend Helm Chart (similar structure)

**File: `sample-app/frontend/helm/values-test.yaml`**
```yaml
replicaCount: 1
image:
  tag: "latest"
backendUrl: "https://backend.test-public.example.com"
ingress:
  hosts:
    - host: frontend.test-public.example.com
      paths:
        - path: /
          pathType: Prefix
```

**File: `sample-app/frontend/helm/values-prod.yaml`**
```yaml
replicaCount: 3
image:
  tag: "latest"
backendUrl: "https://backend.prod-public.example.com"
ingress:
  hosts:
    - host: www.example.com
      paths:
        - path: /
          pathType: Prefix
```

### Step 6.7 — ArgoCD Apps for Sample Application

**File: `argocd/test/applications/templates/backend.yaml`**
```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: backend
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://gitlab.com/YOUR_USERNAME/voyager.git
    path: sample-app/backend/helm
    targetRevision: main
    helm:
      valueFiles:
        - values.yaml
        - values-test.yaml
  destination:
    server: https://kubernetes.default.svc
    namespace: sample-app
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
      - CreateNamespace=true
```

### Day 6 Checklist
- [ ] Prometheus stack deployed to monitoring node pool
- [ ] Alertmanager configured with Discord/Slack notifications
- [ ] Postgres exporter connected to Cloud SQL
- [ ] Loki deployed with GCS backend
- [ ] Promtail collecting logs from all nodes
- [ ] Grafana deployed with auto-provisioned datasources and dashboards
- [ ] Dashboard: Kubernetes cluster metrics (Prometheus)
- [ ] Dashboard: PostgreSQL metrics (Postgres exporter)
- [ ] Dashboard: Application logs (Loki)
- [ ] Sample app backend Helm chart created
- [ ] Sample app frontend Helm chart created
- [ ] Both deployed via ArgoCD to `sample-app` namespace
- [ ] External DNS auto-created DNS records
- [ ] Application accessible and functional (register, login, logout)

---

## DAY 7: CI/CD Pipeline

### Step 7.1 — GitLab CI Pipeline

**Time: ~2-3 hours**

**File: `.gitlab-ci.yml`**
```yaml
stages:
  - test
  - build
  - push-chart
  - deploy-test
  - approval
  - deploy-prod

variables:
  REGION: europe-west1
  REGISTRY: ${REGION}-docker.pkg.dev/voyager-shared-487719/voyager-docker
  HELM_REGISTRY: oci://${REGION}-docker.pkg.dev/voyager-shared-487719/voyager-helm

# ----- TEST -----
backend-test:
  stage: test
  image: golang:1.24-alpine
  script:
    - cd sample-app/backend
    - go test ./tests/... -v
  rules:
    - changes:
        - sample-app/backend/**/*

# ----- BUILD -----
build-backend:
  stage: build
  image: docker:27
  services:
    - docker:27-dind
  before_script:
    - echo "$GCP_SA_KEY" | docker login -u _json_key --password-stdin https://${REGION}-docker.pkg.dev
  script:
    - cd sample-app/backend
    - docker build -t ${REGISTRY}/backend:${CI_COMMIT_SHORT_SHA} -t ${REGISTRY}/backend:latest .
    - docker push ${REGISTRY}/backend:${CI_COMMIT_SHORT_SHA}
    - docker push ${REGISTRY}/backend:latest
  rules:
    - if: $CI_COMMIT_BRANCH == "main"
      changes:
        - sample-app/backend/**/*

build-frontend:
  stage: build
  image: docker:27
  services:
    - docker:27-dind
  before_script:
    - echo "$GCP_SA_KEY" | docker login -u _json_key --password-stdin https://${REGION}-docker.pkg.dev
  script:
    - cd sample-app/frontend
    - docker build -t ${REGISTRY}/frontend:${CI_COMMIT_SHORT_SHA} -t ${REGISTRY}/frontend:latest .
    - docker push ${REGISTRY}/frontend:${CI_COMMIT_SHORT_SHA}
    - docker push ${REGISTRY}/frontend:latest
  rules:
    - if: $CI_COMMIT_BRANCH == "main"
      changes:
        - sample-app/frontend/**/*

# ----- PUSH HELM CHARTS (Optional OCI) -----
push-backend-chart:
  stage: push-chart
  image: alpine/helm:3.16
  before_script:
    - echo "$GCP_SA_KEY" | helm registry login -u _json_key --password-stdin https://${REGION}-docker.pkg.dev
  script:
    - cd sample-app/backend/helm
    - |
      # Update image tag in values
      sed -i "s/tag: .*/tag: \"${CI_COMMIT_SHORT_SHA}\"/" values.yaml
    - helm package .
    - helm push *.tgz ${HELM_REGISTRY}
  rules:
    - if: $CI_COMMIT_BRANCH == "main"

push-frontend-chart:
  stage: push-chart
  image: alpine/helm:3.16
  before_script:
    - echo "$GCP_SA_KEY" | helm registry login -u _json_key --password-stdin https://${REGION}-docker.pkg.dev
  script:
    - cd sample-app/frontend/helm
    - |
      sed -i "s/tag: .*/tag: \"${CI_COMMIT_SHORT_SHA}\"/" values.yaml
    - helm package .
    - helm push *.tgz ${HELM_REGISTRY}
  rules:
    - if: $CI_COMMIT_BRANCH == "main"

# ----- DEPLOY TO TEST -----
deploy-test:
  stage: deploy-test
  image: argoproj/argocd:v2.13
  variables:
    ARGOCD_SERVER: argocd.test-private.example.com
  script:
    - argocd login ${ARGOCD_SERVER} --username admin --password ${ARGOCD_PASSWORD} --grpc-web
    # Update image tags
    - |
      argocd app set backend \
        --helm-set image.tag=${CI_COMMIT_SHORT_SHA} \
        --grpc-web
    - |
      argocd app set frontend \
        --helm-set image.tag=${CI_COMMIT_SHORT_SHA} \
        --grpc-web
    # Sync and wait
    - argocd app sync backend --grpc-web --force --prune
    - argocd app wait backend --grpc-web --timeout 300 --health
    - argocd app sync frontend --grpc-web --force --prune
    - argocd app wait frontend --grpc-web --timeout 300 --health
    # Verify health
    - argocd app get backend --grpc-web | grep -q "Health Status:.*Healthy"
    - argocd app get frontend --grpc-web | grep -q "Health Status:.*Healthy"
  rules:
    - if: $CI_COMMIT_BRANCH == "main"

# ----- MANUAL APPROVAL -----
approve-prod:
  stage: approval
  script:
    - echo "Approved for production deployment"
  when: manual
  allow_failure: false
  rules:
    - if: $CI_COMMIT_BRANCH == "main"

# ----- DEPLOY TO PROD -----
deploy-prod:
  stage: deploy-prod
  image: argoproj/argocd:v2.13
  variables:
    ARGOCD_SERVER: argocd.prod-private.example.com
  script:
    - argocd login ${ARGOCD_SERVER} --username admin --password ${ARGOCD_PROD_PASSWORD} --grpc-web
    - |
      argocd app set backend-prod \
        --helm-set image.tag=${CI_COMMIT_SHORT_SHA} \
        --grpc-web
    - |
      argocd app set frontend-prod \
        --helm-set image.tag=${CI_COMMIT_SHORT_SHA} \
        --grpc-web
    - argocd app sync backend-prod --grpc-web --force --prune
    - argocd app wait backend-prod --grpc-web --timeout 300 --health
    - argocd app sync frontend-prod --grpc-web --force --prune
    - argocd app wait frontend-prod --grpc-web --timeout 300 --health
    - argocd app get backend-prod --grpc-web | grep -q "Health Status:.*Healthy"
    - argocd app get frontend-prod --grpc-web | grep -q "Health Status:.*Healthy"
  needs:
    - approve-prod
  rules:
    - if: $CI_COMMIT_BRANCH == "main"

# ----- ROLLBACK (manual trigger) -----
rollback-test:
  stage: deploy-test
  image: argoproj/argocd:v2.13
  script:
    - argocd login ${ARGOCD_SERVER} --username admin --password ${ARGOCD_PASSWORD} --grpc-web
    - argocd app rollback backend --grpc-web
    - argocd app rollback frontend --grpc-web
  when: manual
  rules:
    - if: $CI_COMMIT_BRANCH == "main"

rollback-prod:
  stage: deploy-prod
  image: argoproj/argocd:v2.13
  script:
    - argocd login ${ARGOCD_SERVER} --username admin --password ${ARGOCD_PROD_PASSWORD} --grpc-web
    - argocd app rollback backend-prod --grpc-web
    - argocd app rollback frontend-prod --grpc-web
  when: manual
  rules:
    - if: $CI_COMMIT_BRANCH == "main"
```

### Step 7.2 — GitLab CI Variables (Settings → CI/CD → Variables)

| Variable | Value | Protected | Masked |
|---|---|---|---|
| `GCP_SA_KEY` | Service account JSON key | Yes | Yes |
| `ARGOCD_PASSWORD` | ArgoCD admin password for test | Yes | Yes |
| `ARGOCD_PROD_PASSWORD` | ArgoCD admin password for prod | Yes | Yes |

### Step 7.3 — ArgoCD Token for CI

```bash
# Create ArgoCD account for CI
# Add to ArgoCD ConfigMap:
kubectl -n argocd edit configmap argocd-cm
# Add:
#   accounts.gitlab-ci: apiKey

# Generate token
argocd account generate-token --account gitlab-ci
# Store in GitLab CI variables
```

### Day 7 Checklist
- [ ] GitLab CI pipeline with all stages configured
- [ ] Backend tests run in pipeline
- [ ] Docker images built and pushed to Artifact Registry
- [ ] Helm charts packaged and pushed (if using OCI)
- [ ] Auto-deploy to test on main branch push
- [ ] Manual approval gate before prod deployment
- [ ] Pipeline fails if ArgoCD sync fails
- [ ] Rollback jobs available (manual trigger)
- [ ] ArgoCD token created for GitLab CI

---

## DAY 8: Production Environment

### Step 8.1 — Copy Test Terraform to Prod

**Time: ~2 hours**

The prod Terraform files are identical to test with these key differences:

| Setting | Test | Prod |
|---|---|---|
| GKE type | **Zonal** (free) | **Regional** (HA, ~$73/mo) |
| GKE zones | 1 zone | 3 zones (multi-AZ) |
| Node pool min | 1 | 2 (per pool) |
| Spot instances | Yes | **No** (reliable) |
| Cloud SQL HA | `ZONAL` | `REGIONAL` (HA) |
| DB tier | `db-f1-micro` | `db-custom-1-3840` |
| Backup retention | 7 days | 30 days |
| PITR log retention | 1 day | 7 days |
| Replicas | 1 | 3 |
| DNS zones | `test-public/private` | `prod-public/private` |
| Log bucket lifecycle | 7 days | 30 days |

**File: `terraform/prod/variables.tf`** (key differences)
```hcl
variable "project_id" {
  default = "voyager-prod-487719"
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
```

### Step 8.2 — Apply Prod Infrastructure

```bash
cd terraform/prod
terraform init
terraform plan -out=plan.tfplan
terraform apply plan.tfplan
# ⏱️ Takes ~20-30 minutes (regional GKE + HA Cloud SQL)
```

### Step 8.3 — Deploy ArgoCD + App-of-Apps to Prod

Same process as test but using `argocd/prod/applications/` with prod values.

### Step 8.4 — Root Domain for Production Frontend

Ensure the prod frontend is accessible at `https://www.example.com`:

```yaml
# In sample-app/frontend/helm/values-prod.yaml
ingress:
  hosts:
    - host: www.example.com
      paths:
        - path: /
          pathType: Prefix
    - host: example.com
      paths:
        - path: /
          pathType: Prefix
```

### Day 8 Checklist
- [ ] Prod VPC, subnets, NAT created
- [ ] Prod GKE cluster (regional, HA, multi-AZ)
- [ ] Prod Cloud SQL (HA, 30-day backups, 7-day PITR)
- [ ] Prod DNS zones (public + private)
- [ ] Prod TLS certificates
- [ ] ArgoCD installed in prod cluster
- [ ] All apps deployed to prod via app-of-apps
- [ ] Production frontend accessible at `https://www.example.com`
- [ ] Register, login, logout works in prod

---

## DAY 9: VPN + Security Hardening (Extra Credit)

### Step 9.1 — WireGuard VPN (Terraform)

**Time: ~2 hours**

**Option A: Self-hosted WireGuard VM (cheapest)**

```hcl
# terraform/test/vpn.tf
resource "google_compute_instance" "wireguard" {
  name         = "wireguard-test"
  machine_type = "e2-micro"  # Free tier eligible
  zone         = "${var.region}-b"

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2404-lts-amd64"
      size  = 10
    }
  }

  network_interface {
    subnetwork = module.vpc.subnets_names[0]
    access_config {}  # Needs public IP for VPN endpoint
  }

  metadata_startup_script = <<-EOF
    #!/bin/bash
    apt-get update && apt-get install -y wireguard
    # WireGuard config generated separately
  EOF

  tags = ["wireguard"]
}

# Firewall rule for WireGuard
resource "google_compute_firewall" "wireguard" {
  name    = "allow-wireguard"
  network = module.vpc.network_name
  allow {
    protocol = "udp"
    ports    = ["51820"]
  }
  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["wireguard"]
}
```

### Step 9.2 — Make Everything Private (Internal Load Balancers)

Change all services to internal LBs:

```yaml
# ArgoCD, Grafana, etc. — set annotation
service:
  type: LoadBalancer
  annotations:
    networking.gke.io/load-balancer-type: Internal
```

Only the production frontend and backend should use **external** load balancers.

### Step 9.3 — Private DNS for Internal Tools

```
argocd.test-private.example.com     → Internal LB IP
grafana.test-private.example.com    → Internal LB IP
prometheus.test-private.example.com → Internal LB IP
```

These resolve only inside the VPC (or via VPN).

### Day 9 Checklist
- [ ] WireGuard VPN operational
- [ ] Can connect to private resources via VPN
- [ ] All non-prod-frontend services use internal LBs
- [ ] Private DNS resolves correctly inside VPC/VPN
- [ ] `nslookup argocd.test-private.example.com` works only via VPN
- [ ] Production frontend remains publicly accessible

---

## DAY 10: Documentation, Cleanup & Review Prep

### Step 10.1 — README.md

**Include:**
1. **Project Overview** — What was built and why
2. **Architecture Diagram** — Use draw.io, Mermaid, or Lucidchart
3. **Cloud Provider Choice** — Why GCP ($300 credits, free zonal GKE, Workload Identity)
4. **Cost Optimization** — Table of decisions and savings
5. **Setup Instructions** — Step-by-step to reproduce
6. **Usage Guide** — How to deploy, monitor, rollback
7. **Security** — MFA, least privilege, private nodes, VPN
8. **Monitoring** — Grafana dashboards, Prometheus alerts
9. **CI/CD** — Pipeline stages, rollback procedure
10. **Bonus Features** — VPN, self-hosted GitLab (if done)

### Step 10.2 — Architecture Diagram

```
┌─────────────────────────────────────────────────────────────────┐
│                        INTERNET                                  │
│                    example.com                                    │
└────────┬──────────────────────────────────┬─────────────────────┘
         │                                  │
    ┌────▼────┐                        ┌────▼────┐
    │ Ext LB  │                        │ Ext LB  │
    │ (Prod)  │                        │ (Test)  │
    └────┬────┘                        └────┬────┘
         │                                  │
┌────────▼──────────────────┐  ┌───────────▼──────────────────┐
│  PROD PROJECT              │  │  TEST PROJECT                 │
│  ┌──────────────────────┐  │  │  ┌──────────────────────┐    │
│  │  GKE Regional (HA)   │  │  │  │  GKE Zonal (Free)    │    │
│  │  ┌────┐ ┌────┐ ┌───┐│  │  │  │  ┌────┐ ┌────┐ ┌───┐│    │
│  │  │Main│ │Mon.│ │Tool││  │  │  │  │Main│ │Mon.│ │Tool││    │
│  │  └────┘ └────┘ └───┘│  │  │  │  └────┘ └────┘ └───┘│    │
│  └──────────────────────┘  │  │  └──────────────────────┘    │
│  ┌──────────────────────┐  │  │  ┌──────────────────────┐    │
│  │ Cloud SQL HA          │  │  │  │ Cloud SQL (Zonal)    │    │
│  └──────────────────────┘  │  │  └──────────────────────┘    │
│  ┌──────────────────────┐  │  │  ┌──────────────────────┐    │
│  │ VPC / NAT / DNS       │  │  │  │ VPC / NAT / DNS      │    │
│  └──────────────────────┘  │  │  └──────────────────────┘    │
└────────────────────────────┘  └──────────────────────────────┘
                    │                        │
         ┌──────────▼────────────────────────▼──┐
         │          SHARED PROJECT               │
         │  ┌────────────────────────────────┐   │
         │  │  Artifact Registry (Docker+Helm)│   │
         │  └────────────────────────────────┘   │
         │  ┌────────────────────────────────┐   │
         │  │  Terraform State Bucket         │   │
         │  └────────────────────────────────┘   │
         └───────────────────────────────────────┘
```

### Step 10.3 — Cleanup / Nuke Scripts

**File: `scripts/nuke-test.sh`**
```bash
#!/bin/bash
# Destroy test infrastructure to save costs
cd terraform/test
terraform destroy -auto-approve
echo "Test infrastructure destroyed. Run 'terraform apply' to rebuild."
```

**File: `scripts/rebuild-test.sh`**
```bash
#!/bin/bash
cd terraform/test
terraform init
terraform apply -auto-approve
echo "Test infrastructure rebuilt."
```

### Step 10.4 — Review Preparation Checklist

**Must be able to demonstrate:**
- [ ] Push code → auto deploy to test
- [ ] Manual approve → deploy to prod
- [ ] Grafana dashboards (cluster metrics, DB metrics, app logs)
- [ ] Prometheus alerts fire and notify Discord/Slack
- [ ] Rollback a version (via ArgoCD or CI pipeline)
- [ ] External DNS auto-creates records (add new subdomain to Ingress)
- [ ] All tools accessible only via VPN (private DNS)
- [ ] Explain every cost decision

**Must be able to explain:**
- [ ] Why GCP (credits, free zonal GKE, Workload Identity)
- [ ] Why NAT gateway (outbound internet for private nodes)
- [ ] Why private nodes (no attack surface, compliance)
- [ ] HA vs non-HA tradeoffs
- [ ] Internal vs external load balancers
- [ ] Public vs private DNS zones
- [ ] TLS certificates purpose
- [ ] Least privilege principle
- [ ] PITR vs daily backups
- [ ] App-of-apps pattern in ArgoCD
- [ ] External Secrets workflow
- [ ] GitOps deployment model
- [ ] Blast radius control (separate projects)
- [ ] "Test is disposable, prod is resilient"

---

## Quick Reference: Kubectl Verification Commands

```bash
# Check all pods and which nodes they're on
kubectl get pods -A -o wide

# Verify node pool assignment
kubectl get pods -n monitoring -o wide    # Should be on monitoring nodes
kubectl get pods -n argocd -o wide        # Should be on tools nodes
kubectl get pods -n sample-app -o wide    # Should be on main nodes

# Check namespaces
kubectl get ns

# Check External Secrets
kubectl get externalsecrets -A
kubectl get secretstores -A

# Check certificates
kubectl get certificates -A

# Check ingresses
kubectl get ingress -A

# ArgoCD apps
argocd app list
```

---

## Timeline Summary

| Day | Focus | Key Deliverables |
|---|---|---|
| **1** | Landing Zone + Repo | 3 GCP projects, GitLab monorepo, billing alerts, MFA |
| **2** | Shared Infrastructure | Artifact Registry, IAM cross-project access |
| **3** | Network + Test Cluster | VPC, NAT, GKE (3 node pools), firewall rules |
| **4** | DNS + ArgoCD + Monitoring | DNS zones, TLS certs, ArgoCD, app-of-apps setup |
| **5** | Database + Secrets + DNS | Cloud SQL, External Secrets, External DNS |
| **6** | Monitoring + Sample App | Prometheus, Grafana, Loki, Promtail, deploy app |
| **7** | CI/CD Pipeline | GitLab CI (test→build→push→deploy→approve→prod) |
| **8** | Production Environment | Prod GKE (HA), Prod DB (HA), full prod deployment |
| **9** | VPN + Hardening | WireGuard, internal LBs, private DNS only |
| **10** | Documentation + Review | README, diagrams, cleanup scripts, review prep |

---

## Critical Reminders

1. **NEVER commit secrets to Git** — use `.gitignore`, Secret Manager, CI variables
2. **Terraform only installs ArgoCD** — everything else through ArgoCD
3. **Same Helm chart, different values** — test vs prod differ only in values files
4. **Spot instances in test only** — prod needs reliability
5. **Destroy test nightly** if not using → saves 70% of test costs
6. **Monitor billing daily** during the project
7. **Document everything** — the review tests understanding, not just working infra

---
---

# PROJECT STATUS & REMAINING WORK

> **Last updated:** 2026-02-18

---

## Overall Progress Map

```
 PHASE                          STATUS       NOTES
 ─────────────────────────────────────────────────────────────────
 1. GCP Projects (3)            ✅ DONE      shared / test / prod projects created
 2. Billing Alerts              ✅ DONE      25%/50%/75% thresholds set
 3. Terraform State Bucket      ✅ DONE      gs://voyager-terraform-state-487719
 4. terraform/shared            ✅ APPLIED   2 Artifact Registry repos (voyager + voyager-helm)
    └─ AR reader binding        ⚠️ PENDING   test_gke_sa_email not set → re-apply needed
 5. terraform/test              ✅ APPLIED   VPC, GKE (4 nodes), Cloud SQL, DNS, Secrets, Storage
 6. ArgoCD (test cluster)       ✅ RUNNING   7 pods healthy on tools node pool, LB 10.0.0.6
 7. ArgoCD test templates       ✅ DONE      10 Application templates + ClusterSecretStore
 8. ArgoCD prod templates       ✅ FIXED     Was copy of test — all test→prod refs corrected
 9. Backend helm templates      ✅ DONE      6 files: _helpers, configmap, externalsecret, deployment, service, ingress
10. Frontend helm templates     ✅ DONE      5 files: _helpers, configmap, deployment, service, ingress
11. Helm values (all envs)      ✅ FIXED     prod indentation, secret keys, image paths all corrected
12. .gitlab-ci.yml              ✅ FIXED     YAML syntax error (tag: mapping) resolved
13. App-of-Apps registration    ❌ PENDING   Need git push then argocd app create
14. Domain NS delegation        ❌ PENDING   NS records not pointed to Google Cloud DNS
15. GitLab CI variable          ❌ PENDING   GCP_SA_KEY not set
16. Shared AR reader binding    ❌ PENDING   Re-apply shared terraform with SA email
17. terraform/prod              ❌ PENDING   Files ready, not applied (APIs may not be enabled)
18. Prod GKE cluster            ❌ PENDING   Depends on terraform/prod apply
19. Prod app-of-apps            ❌ PENDING   Depends on prod cluster
20. README.md                   ❌ PENDING   Architecture diagram, setup guide
```

---

## Step-by-Step: What Remains (In Order)

### STEP A — Push to GitLab & Fix Shared Terraform (10 min)

```bash
# 1. Update shared terraform with test GKE SA email
cd terraform/shared
# Edit variables.tf or create terraform.tfvars:
cat > terraform.tfvars << 'EOF'
test_gke_sa_email = "gke-nodes-test@voyager-test-487719.iam.gserviceaccount.com"
EOF
terraform plan -out=plan.tfplan
terraform apply plan.tfplan

# 2. Push all code to GitLab
cd /home/mohamed/04-devops/08-voyager/voyager
git add -A
git commit -m "feat: complete helm templates, fix all prod configs, fix CI pipeline"
git push origin main
```

### STEP B — Create CI/CD Service Account & Set GitLab Variable (15 min)

```bash
# 1. Create a CI/CD service account in the shared project
gcloud iam service-accounts create ci-cd-writer \
  --display-name="CI/CD AR Writer" \
  --project=voyager-shared-487719

# 2. Grant Artifact Registry Writer role
gcloud projects add-iam-policy-binding voyager-shared-487719 \
  --member="serviceAccount:ci-cd-writer@voyager-shared-487719.iam.gserviceaccount.com" \
  --role="roles/artifactregistry.writer"

# 3. Create and download the key
gcloud iam service-accounts keys create /tmp/ci-cd-key.json \
  --iam-account=ci-cd-writer@voyager-shared-487719.iam.gserviceaccount.com

# 4. Base64 encode the key (for _json_key_base64 auth method)
base64 -w 0 /tmp/ci-cd-key.json
# Copy this output — you'll paste it into GitLab
```

Then in **GitLab → Settings → CI/CD → Variables**:
| Key | Value | Type | Protected | Masked |
|---|---|---|---|---|
| `GCP_SA_KEY` | (base64 output from above) | Variable | Yes | Yes |

### STEP C — Configure Domain DNS (15 min)

Your test DNS nameservers (from `terraform output`):
```
ns-cloud-e1.googledomains.com
ns-cloud-e2.googledomains.com
ns-cloud-e3.googledomains.com
ns-cloud-e4.googledomains.com
```

**At your domain registrar** (Namecheap, Cloudflare, Google Domains, etc.):

1. **You need a real domain** (e.g., `example.com` — replace with your actual domain)
2. Create **NS records** for the subdomain `test-public` pointing to the 4 Google nameservers above
3. Create **NS records** for `test-private` pointing to the same nameservers (if needed externally)

**Example at Namecheap (Advanced DNS tab):**
| Type | Host | Value |
|---|---|---|
| NS | test-public | ns-cloud-e1.googledomains.com |
| NS | test-public | ns-cloud-e2.googledomains.com |
| NS | test-public | ns-cloud-e3.googledomains.com |
| NS | test-public | ns-cloud-e4.googledomains.com |

**If you delegated the ENTIRE domain** to Google Cloud DNS (recommended):
- Change registrar nameservers to Google's NS servers
- Then Google Cloud DNS manages ALL records (test-public, prod-public, etc.)

**Verify DNS delegation:**
```bash
# Should return Google's NS servers
dig NS test-public.example.com +short

# After External DNS creates records, verify:
dig backend.test-public.example.com +short
dig frontend.test-public.example.com +short
```

### STEP D — Register ArgoCD App-of-Apps (5 min)

```bash
# Port-forward to ArgoCD (in a separate terminal)
kubectl port-forward svc/argocd-server -n argocd 8080:80 &

# Login to ArgoCD
argocd login localhost:8080 --username admin --password aJrjvaEj3mFIbT67 --insecure

# Register the app-of-apps for test environment
argocd app create voyager-test-apps \
  --repo https://gitlab.com/sakr970/voyager-gitlab.git \
  --path argocd/test/applications \
  --dest-server https://kubernetes.default.svc \
  --dest-namespace argocd \
  --sync-policy automated \
  --auto-prune \
  --self-heal

# Verify all child apps appear
argocd app list
kubectl get applications -n argocd --no-headers
```

**Expected apps after sync:**
```
NAME                STATUS    HEALTH
voyager-test-apps   Synced    Healthy
external-dns        Synced    Healthy
external-secrets    Synced    Healthy
gcp-secret-store    Synced    Healthy
prometheus          Synced    Healthy
grafana             Synced    Healthy
loki                Synced    Healthy
promtail            Synced    Healthy
postgres-exporter   Synced    Healthy
backend             Synced    Healthy
frontend            Synced    Healthy
```

### STEP E — Verify Test Deployment (15 min)

```bash
# Check all pods are running on correct node pools
kubectl get pods -n sample-app -o wide      # main nodes
kubectl get pods -n monitoring -o wide      # monitoring nodes
kubectl get pods -n argocd -o wide          # tools nodes
kubectl get pods -n external-dns -o wide    # tools nodes
kubectl get pods -n external-secrets -o wide # tools nodes

# Check External Secrets are working
kubectl get externalsecrets -n sample-app
kubectl get secrets -n sample-app

# Check ingresses got external IPs
kubectl get ingress -n sample-app

# Check DNS records were created by External DNS
dig backend.test-public.example.com +short
dig frontend.test-public.example.com +short

# Test the app
curl -k https://backend.test-public.example.com/ping
curl -k https://frontend.test-public.example.com
```

### STEP F — Production Environment (1-2 hours)

```bash
# 1. Enable APIs on voyager-prod-487719 (if not done)
gcloud services enable \
  container.googleapis.com \
  compute.googleapis.com \
  sqladmin.googleapis.com \
  servicenetworking.googleapis.com \
  cloudresourcemanager.googleapis.com \
  iam.googleapis.com \
  dns.googleapis.com \
  secretmanager.googleapis.com \
  certificatemanager.googleapis.com \
  --project=voyager-prod-487719

# 2. Grant terraform SA roles on prod project
gcloud projects add-iam-policy-binding voyager-prod-487719 \
  --member="serviceAccount:terraform-admin@voyager-shared-487719.iam.gserviceaccount.com" \
  --role="roles/editor"
# (add other roles as needed — same as test project)

# 3. Apply prod infrastructure
cd terraform/prod
terraform init
terraform plan -out=plan.tfplan
terraform apply plan.tfplan
# ⏱️ Takes ~15-20 minutes (GKE + Cloud SQL)

# 4. Connect to prod cluster
gcloud container clusters get-credentials voyager-prod \
  --region europe-west1 \
  --project voyager-prod-487719

# 5. Register prod app-of-apps (same pattern as test)
kubectl port-forward svc/argocd-server -n argocd 8081:80 &
argocd login localhost:8081 --username admin --password <PROD_ARGOCD_PASSWORD> --insecure
argocd app create voyager-prod-apps \
  --repo https://gitlab.com/sakr970/voyager-gitlab.git \
  --path argocd/prod/applications \
  --dest-server https://kubernetes.default.svc \
  --dest-namespace argocd \
  --sync-policy automated \
  --auto-prune \
  --self-heal

# 6. Update shared terraform with prod GKE SA email
cd terraform/shared
# Add to terraform.tfvars:
#   prod_gke_sa_email = "gke-nodes-prod@voyager-prod-487719.iam.gserviceaccount.com"
terraform plan -out=plan.tfplan && terraform apply plan.tfplan
```

### STEP G — README & Documentation (30 min)

Write `README.md` with:
- Project overview
- Architecture diagram (Mermaid or draw.io)
- Setup instructions
- CI/CD pipeline description
- Monitoring dashboard access
- Rollback procedures

---

## Domain Guide: What You Need & How to Connect

### What domain is needed?

You need **one root domain** (e.g., `example.com`). Subdomains are managed by Google Cloud DNS:

| Subdomain | Purpose | Created By |
|---|---|---|
| `test-public.example.com` | Test environment public zone | Terraform (dns.tf) |
| `test-private.example.com` | Test environment private zone | Terraform (dns.tf) |
| `prod-public.example.com` | Prod environment public zone | Terraform (dns.tf) |
| `prod-private.example.com` | Prod environment private zone | Terraform (dns.tf) |
| `backend.test-public.example.com` | Test backend ingress | External DNS (automatic) |
| `frontend.test-public.example.com` | Test frontend ingress | External DNS (automatic) |
| `backend.prod-public.example.com` | Prod backend ingress | External DNS (automatic) |
| `www.example.com` | Prod frontend (root domain) | External DNS (automatic) |
| `db.test-private.example.com` | Cloud SQL test (private) | Terraform (database.tf) |
| `db.prod-private.example.com` | Cloud SQL prod (private) | Terraform (database.tf) |
| `argocd.test-private.example.com` | ArgoCD UI (private) | Grafana/ArgoCD ingress |
| `grafana.test-private.example.com` | Grafana UI (private) | Grafana ingress |

### How to link your domain:

**Option 1: Delegate subdomains only** (keep registrar managing root)
- At registrar, create NS records for `test-public`, `prod-public` pointing to Google Cloud DNS nameservers
- Your registrar still manages `example.com` and `www.example.com`

**Option 2: Delegate entire domain** (recommended — full control)
- Change registrar nameservers to Google Cloud DNS nameservers
- Google Cloud DNS manages everything
- Create a top-level zone in terraform/shared for `example.com`

### Where to buy:
- Namecheap (~$10/year for .com)
- Cloudflare Registrar (at-cost pricing)
- Porkbun (~$9/year)
- Google Domains (now Squarespace Domains)

### After purchase:
1. Run `terraform output dns_nameservers` in terraform/test
2. Run `terraform output dns_nameservers` in terraform/prod (after apply)
3. Point NS records at registrar to those nameservers
4. Wait 15-60 minutes for DNS propagation
5. Verify with `dig NS test-public.yourdomain.com`

---

## Variables & Credentials Guide

### Required GitLab CI/CD Variables

| Variable | Value | How to Get |
|---|---|---|
| `GCP_SA_KEY` | Base64-encoded JSON key | See Step B above — `base64 -w 0 /tmp/ci-cd-key.json` |

### Required Terraform Variables

**terraform/shared/terraform.tfvars:**
```hcl
test_gke_sa_email = "gke-nodes-test@voyager-test-487719.iam.gserviceaccount.com"
prod_gke_sa_email = "gke-nodes-prod@voyager-prod-487719.iam.gserviceaccount.com"  # after prod apply
```

### Values You Need to Replace Across the Project

If your domain is NOT `example.com`, search-and-replace these strings in the entire project:

```bash
# Find all files referencing example.com
grep -r "example.com" --include="*.yaml" --include="*.tf" --include="*.yml" .

# Key files to update:
# - argocd/test/applications/templates/*.yaml  (domainFilters, hosts)
# - argocd/prod/applications/templates/*.yaml  (domainFilters, hosts)
# - sample-app-main/backend/helm/values*.yaml  (ingress hosts, CLIENT_URL)
# - sample-app-main/frontend/helm/values*.yaml (ingress hosts, backendUrl)
# - terraform/test/dns.tf                      (dns_name)
# - terraform/test/database.tf                 (DNS record name)
# - terraform/prod/dns.tf                      (dns_name)
# - terraform/prod/database.tf                 (DNS record name)
```

### GCP Credentials Already In Use

| Credential | Location | Purpose |
|---|---|---|
| `terraform-admin@voyager-shared-487719` SA key | Local `~/.config/gcloud` or `GOOGLE_APPLICATION_CREDENTIALS` | Terraform operations |
| ArgoCD admin password | `aJrjvaEj3mFIbT67` | ArgoCD UI login |
| Cloud SQL password | Terraform state (sensitive) / Secret Manager `voyager-test-db-password` | DB access |
| JWT key | Secret Manager `voyager-test-jwt-key` | Backend auth |

### How to extract values from GCP:

```bash
# Get terraform outputs
cd terraform/test && terraform output

# Get Cloud SQL private IP
terraform output db_private_ip

# Get DNS nameservers
terraform output dns_nameservers

# Get GKE node SA email (needed for shared terraform)
terraform output gke_node_sa_email

# Get ArgoCD admin password (if changed)
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d

# Get a secret from Secret Manager
gcloud secrets versions access latest \
  --secret=voyager-test-db-password \
  --project=voyager-test-487719

# List all service accounts
gcloud iam service-accounts list --project=voyager-test-487719
gcloud iam service-accounts list --project=voyager-shared-487719
```

---

## Bugs Fixed (Session Log)

| # | File | Bug | Fix |
|---|---|---|---|
| 1 | `.gitlab-ci.yml:84` | `tag: ` in sed expression parsed as YAML mapping | Wrapped sed lines in YAML single quotes |
| 2 | `backend/helm/values-prod.yaml` | `env` + `externalSecrets` nested under `ingress:` (wrong indent) | Moved to top-level |
| 3 | `backend/helm/values-prod.yaml` | Secret keys `voyager-test-*` | Changed to `voyager-prod-*` |
| 4 | `backend/helm/values-prod.yaml` | `CLIENT_URL: "http://..."` | Changed to `https://` |
| 5 | `frontend/helm/values.yaml` | `image.repository: voyager-docker/frontend` | Changed to `voyager/frontend` |
| 6 | `frontend/helm/values-prod.yaml` | Missing `image.repository` override | Added correct AR path |
| 7 | `frontend/helm/values-prod.yaml` | `backendUrl: "https://www.example.com"` (wrong) | Changed to `https://backend.prod-public.example.com` |
| 8 | `frontend/helm/Chart.yaml` | Duplicate `appVersion` line | Removed duplicate |
| 9 | `argocd/prod/applications/Chart.yaml` | Name/description said "test" | Changed to "prod" |
| 10 | `argocd/prod/**/backend.yaml` | Referenced `values-test.yaml` | Changed to `values-prod.yaml` |
| 11 | `argocd/prod/**/frontend.yaml` | Referenced `values-test.yaml` | Changed to `values-prod.yaml` |
| 12 | `argocd/prod/**/external-dns.yaml` | All test project/domains/SA references | Changed to prod equivalents |
| 13 | `argocd/prod/**/external-secrets.yaml` | Test SA reference | Changed to prod SA |
| 14 | `argocd/prod/**/gcp-secret-manager.yaml` | Path `argocd/test/manifests` | Changed to `argocd/prod/manifests` |
| 15 | `argocd/prod/**/loki.yaml` | Test bucket + test SA | Changed to prod equivalents |
| 16 | `argocd/prod/**/postgres-exporter.yaml` | Test DB host | Changed to `db.prod-private.example.com` |
| 17 | `argocd/prod/manifests/cluster-secret-store.yaml` | All test project/cluster refs | Changed to prod equivalents |
| 18 | `argocd/test+prod/**/external-dns.yaml` | Invalid `valuesFiles:` key | Removed (correct key is `valueFiles:`) |
| 19 | `terraform/prod/variables.tf` | Missing `region` variable | Added `region = "europe-west1"` |
| 20 | `terraform/prod/database.tf` | Hardcoded `db-f1-micro` + no HA + no backups | Uses `var.db_tier`, `var.db_availability_type`, backups enabled |
| 21 | `terraform/prod/gke.tf` | Hardcoded single zone + spot=true | Uses `var.gke_zones` (multi-AZ) + `var.use_spot_nodes` (false) |
