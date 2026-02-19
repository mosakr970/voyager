# Voyager — Cloud Migration Project

A full cloud migration of a sample web application (React + Go + PostgreSQL) to Google Cloud Platform, with two environments (test + prod), GitOps deployment, monitoring, and CI/CD.

## Architecture

```
                        ┌──────────────┐
                        │   Gitea/Git  │
                        │  (source)    │
                        └──────┬───────┘
                               │
                        ┌──────▼───────┐
                        │  GitLab CI   │
                        │  Pipeline    │
                        └──────┬───────┘
                               │ push images
                        ┌──────▼───────┐
                        │  Artifact    │
                        │  Registry    │   voyager-shared project
                        └──────┬───────┘
                               │
              ┌────────────────┼────────────────┐
              │                                  │
     ┌────────▼─────────┐             ┌──────────▼────────┐
     │  TEST Cluster     │             │  PROD Cluster      │
     │  (single zone)    │             │  (3 zones, HA)     │
     │                   │             │                    │
     │  ┌─────────────┐  │             │  ┌──────────────┐  │
     │  │ ArgoCD      │──┤  watches    │  │ ArgoCD       │──┤
     │  └─────────────┘  │  Git repo   │  └──────────────┘  │
     │                   │             │                    │
     │  main pool:       │             │  main pool:        │
     │   backend (1 pod) │             │   backend (3 pods) │
     │   frontend (1pod) │             │   frontend (3 pods)│
     │                   │             │                    │
     │  tools pool:      │             │  tools pool:       │
     │   ArgoCD          │             │   ArgoCD           │
     │   ExternalSecrets │             │   ExternalSecrets  │
     │   ExternalDNS     │             │   ExternalDNS      │
     │                   │             │                    │
     │  monitoring pool: │             │  monitoring pool:  │
     │   Prometheus      │             │   Prometheus       │
     │   Grafana         │             │   Grafana          │
     │   Loki + Promtail │             │   Loki + Promtail  │
     │   PG Exporter     │             │   PG Exporter      │
     └────────┬──────────┘             └──────────┬─────────┘
              │                                   │
     ┌────────▼──────────┐             ┌──────────▼─────────┐
     │  Cloud SQL        │             │  Cloud SQL (HA)    │
     │  (test, no HA)    │             │  (prod, regional)  │
     └───────────────────┘             └────────────────────┘
```

## GCP Projects

| Project | ID | Purpose |
|---------|-----|---------|
| Shared | `voyager-shared-487719` | Artifact Registry, Terraform state bucket |
| Test | `voyager-test-487719` | Single-zone GKE, small DB, spot nodes |
| Prod | `voyager-prod-487719` | Multi-zone HA GKE, HA DB, on-demand nodes |

## Domain

- Root domain: `trave.lol` (Namecheap)
- Test: `*.test-public.trave.lol`
- Prod: `*.prod-public.trave.lol`

## Repository Structure

```
voyager/
├── terraform/           # Infrastructure as Code
│   ├── shared/          # Artifact Registry, cross-project IAM
│   ├── test/            # VPC, GKE, Cloud SQL, DNS, ArgoCD
│   └── prod/            # Same resources, HA + multi-zone
├── argocd/              # ArgoCD Application manifests
│   ├── test/            # App-of-apps for test
│   └── prod/            # App-of-apps for prod
├── sample-app-main/     # Application source code
│   ├── backend/         # Go API + Helm chart
│   └── frontend/        # React app + Helm chart
├── helm-charts/         # Shared Helm chart templates
├── .gitlab-ci.yml       # CI/CD pipeline
├── explain.md           # Detailed system explanation
├── answer.md            # Review question answers
└── README.md            # This file
```

## Setup Instructions

### Prerequisites
- `gcloud` CLI authenticated
- `terraform` >= 1.5.0
- `kubectl`
- `helm`

### Deploy Infrastructure

```bash
# 1. Shared (Artifact Registry + IAM)
cd terraform/shared && terraform init && terraform apply

# 2. Test environment
cd ../test && terraform init && terraform apply

# 3. Prod environment
cd ../prod && terraform init && terraform apply
```

Terraform installs ArgoCD on each cluster. ArgoCD then watches Git and deploys all other services automatically.

### Connect to Clusters

```bash
# Test
gcloud container clusters get-credentials voyager-test \
  --zone europe-west1-b --project voyager-test-487719

# Prod
gcloud container clusters get-credentials voyager-prod \
  --region europe-west1 --project voyager-prod-487719
```

### DNS Setup (Namecheap)

Add NS records at Namecheap pointing to GCP Cloud DNS name servers:

| Host | Type | Value |
|------|------|-------|
| test-public | NS | ns-cloud-c1 through c4.googledomains.com |
| prod-public | NS | ns-cloud-b1 through b4.googledomains.com |

## CI/CD Pipeline

The GitLab CI pipeline (`.gitlab-ci.yml`) runs on push to `main`:

1. **Test** — `go build` + `go vet` on the backend
2. **Build** — Docker build + push to Artifact Registry (tagged with commit SHA)
3. **Deploy Test** — Update image tags in Git → ArgoCD auto-syncs to test cluster
4. **Approval** — Manual gate (reviewer clicks approve in GitLab)
5. **Deploy Prod** — Update image tags → ArgoCD auto-syncs to prod cluster

## Monitoring Dashboard Access

Grafana runs inside the cluster on an internal service. Access via port-forward:

```bash
kubectl port-forward svc/grafana -n monitoring 3000:80
```

**Dashboards included:**
- Kubernetes cluster metrics (Prometheus)
- PostgreSQL database metrics (Postgres Exporter)
- Application logs (Loki)

**Alerts:** Configured to send to Discord via webhook.

## Rollback Procedures

```bash
# Option 1: Git revert (preferred — GitOps way)
git revert <commit-sha>
git push   # ArgoCD auto-syncs the rollback

# Option 2: ArgoCD UI rollback
argocd app history backend
argocd app rollback backend <revision>
```

## Cost Optimization

| Strategy | Savings |
|----------|---------|
| Test: zonal cluster (free control plane) | ~$73/month |
| Test: spot/preemptible nodes | ~60-80% on compute |
| Test: no HA database | ~$23/month |
| Monitoring pool: min_count=0 | Autoscales to zero when idle |
| Artifact Registry lifecycle policies | Prevents storage bloat |
| GCS log lifecycle: 7-day auto-delete | Minimal storage costs |