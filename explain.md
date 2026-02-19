# How This System Works

## The Big Picture (in simple words)

We migrated a web app (React frontend + Go backend + PostgreSQL database) from running locally into Google Cloud. The app runs on **two separate environments** (test and prod) so we can safely test changes before they go live.

Everything is managed as code — infrastructure is defined in Terraform files, app deployments are Helm charts synced by ArgoCD, and a CI/CD pipeline automates building and deploying.

---

## Three GCP Projects

```
┌──────────────────────────────────────────────────────────────────────┐
│                        Google Cloud Platform                         │
│                                                                      │
│  ┌──────────────┐   ┌──────────────────┐   ┌──────────────────┐     │
│  │   SHARED      │   │      TEST        │   │      PROD        │     │
│  │               │   │                  │   │                  │     │
│  │ • Artifact    │   │ • GKE cluster    │   │ • GKE cluster    │     │
│  │   Registry    │◄──│   (1 zone)       │   │   (3 zones, HA)  │     │
│  │   (Docker     │   │ • Cloud SQL      │   │ • Cloud SQL      │     │
│  │    images)    │◄──│   (no HA)        │   │   (HA, backups)  │     │
│  │               │   │ • DNS zone       │   │ • DNS zone       │     │
│  │ • Terraform   │   │ • Secret Manager │   │ • Secret Manager │     │
│  │   state       │   │ • GCS logs       │   │ • GCS logs       │     │
│  │   bucket      │   │ • ArgoCD         │   │ • ArgoCD         │     │
│  └──────────────┘   └──────────────────┘   └──────────────────┘     │
└──────────────────────────────────────────────────────────────────────┘
```

| Project | Purpose | Key Resources |
|---------|---------|---------------|
| **voyager-shared** | Stores things both environments share | Artifact Registry (Docker images), Terraform state bucket |
| **voyager-test** | Non-production testing | Single-zone GKE, small DB, spot nodes, no HA |
| **voyager-prod** | Live production | Multi-zone GKE (HA), HA database, backups, on-demand nodes |

---

## How Is Everything Connected?

### The Full Workflow (from code push to running app)

```
Developer pushes code to Gitea (main branch)
           │
           ▼
┌─────────────────────────────────────────────┐
│              GitLab CI Pipeline              │
│                                              │
│  1. TEST   ─► Run go build, go vet          │
│  2. BUILD  ─► Docker build backend image     │
│             ─► Docker build frontend image    │
│             ─► Push images to Artifact Reg.  │
│  3. DEPLOY ─► Update image tags in Git       │
│     TEST      (values-test.yaml)             │
│  4. APPROVE─► Manual gate (human clicks)     │
│  5. DEPLOY ─► Update image tags in Git       │
│     PROD      (values-prod.yaml)             │
└─────────────────────────────────────────────┘
           │
           │  Git commit triggers ArgoCD sync
           ▼
┌─────────────────────────────────────────────┐
│          ArgoCD (in each cluster)            │
│                                              │
│  Watches Git repo for changes               │
│  Compares desired state (Git) vs actual     │
│  Auto-syncs: deploys/updates Helm charts    │
│                                              │
│  App-of-Apps pattern:                        │
│  ┌─ voyager-{env}-apps (parent)             │
│  │   ├── backend                            │
│  │   ├── frontend                           │
│  │   ├── external-dns                       │
│  │   ├── external-secrets                   │
│  │   ├── gcp-secret-store                   │
│  │   ├── kube-prometheus-stack              │
│  │   ├── grafana                            │
│  │   ├── loki                               │
│  │   ├── promtail                           │
│  │   ├── postgres-exporter                  │
│  │   └── monitoring-secrets                 │
│  └──────────────────────────────────────────│
└─────────────────────────────────────────────┘
           │
           ▼
┌─────────────────────────────────────────────┐
│         Kubernetes Cluster (GKE)             │
│                                              │
│  Node Pool: main                             │
│  ├── backend pods (Go API)  ◄── pulls       │
│  │     reads secrets from      secrets       │
│  │     Secret Manager via      from GCP      │
│  │     External Secrets                      │
│  ├── frontend pods (React/Nginx)             │
│  │     talks to backend via                  │
│  │     Ingress URL                           │
│  │                                           │
│  Node Pool: tools                            │
│  ├── ArgoCD                                  │
│  ├── External Secrets                        │
│  ├── External DNS ──► auto-creates DNS       │
│  │                    records in Cloud DNS    │
│  │                                           │
│  Node Pool: monitoring                       │
│  ├── Prometheus ──► scrapes metrics          │
│  ├── Grafana    ──► dashboards               │
│  ├── Loki       ──► stores logs in GCS       │
│  ├── Promtail   ──► ships logs to Loki       │
│  └── Postgres Exporter ──► DB metrics        │
└─────────────────────────────────────────────┘
           │
           ▼
┌─────────────────────────────────────────────┐
│           Cloud SQL (PostgreSQL)              │
│  Private IP only, inside VPC                 │
│  Accessible at db.{env}-private.trave.lol    │
└─────────────────────────────────────────────┘
```

---

## How Each Service Works

### 1. Terraform (Infrastructure as Code)
- Defines ALL cloud resources: VPC, GKE clusters, databases, DNS zones, secrets, storage buckets
- Separate folders for `shared/`, `test/`, `prod/` — same structure, different variables
- State stored remotely in GCS bucket so team can share it
- **Only installs ArgoCD** — everything else is deployed by ArgoCD

### 2. ArgoCD (GitOps Deployment)
- Installed by Terraform Helm provider (the only exception)
- Watches the Git repo for changes
- Uses "App-of-Apps" pattern: one parent Application resource creates all child apps
- Each child app is a Helm chart (backend, frontend, prometheus, grafana, etc.)
- Auto-sync + self-heal: if someone manually changes something in the cluster, ArgoCD reverts it

### 3. External Secrets
- Runs inside the cluster
- Connects to GCP Secret Manager using Workload Identity (no keys needed)
- Pulls database passwords, JWT keys → creates Kubernetes Secrets
- Backend pods read these secrets as environment variables

### 4. External DNS
- Runs inside the cluster
- Watches Ingress resources for hostnames
- Auto-creates DNS A records in Cloud DNS
- Example: deploying `frontend.test-public.trave.lol` Ingress → External DNS creates the DNS record

### 5. Monitoring Stack
- **Prometheus**: scrapes metrics from all pods, nodes, and database exporter
- **Grafana**: dashboards for cluster metrics, database metrics, logs
- **Loki**: central log storage (logs stored in GCS bucket)
- **Promtail**: DaemonSet on every node, ships container logs to Loki
- **Postgres Exporter**: connects to Cloud SQL, exports DB metrics for Prometheus

### 6. CI/CD Pipeline (GitLab CI)
- Triggered on every push to `main` branch
- Builds Docker images, pushes to Artifact Registry in shared project
- Updates image tags in values-test.yaml (auto-deploys to test via ArgoCD)
- Manual approval gate before prod deployment
- Updates values-prod.yaml after approval (deploys to prod via ArgoCD)

---

## Network Architecture

```
                    Internet
                       │
                       ▼
                 ┌───────────┐
                 │ Cloud DNS  │   trave.lol
                 │ (public)   │   test-public.trave.lol
                 └─────┬─────┘   prod-public.trave.lol
                       │
                       ▼
              ┌─────────────────┐
              │  GCE Ingress    │   External Load Balancer
              │  (public-facing)│   (frontend, backend)
              └────────┬────────┘
                       │
          ┌────────────┼──────────────┐
          │      VPC (10.0.0.0/20)    │
          │            │              │
          │   ┌────────┴────────┐     │
          │   │  GKE Cluster    │     │
          │   │  (private nodes)│     │
          │   │   ┌──────────┐  │     │
          │   │   │  Pods    │  │     │
          │   │   └──────────┘  │     │
          │   └─────────────────┘     │
          │            │              │
          │   ┌────────┴────────┐     │
          │   │  Internal LB    │     │  ArgoCD, Grafana
          │   │  (private only) │     │  (not public)
          │   └─────────────────┘     │
          │            │              │
          │   ┌────────┴────────┐     │
          │   │  Cloud SQL      │     │  Private IP only
          │   │  (VPC peered)   │     │
          │   └─────────────────┘     │
          │            │              │
          │   ┌────────┴────────┐     │
          │   │  Cloud NAT      │     │  Outbound internet
          │   └─────────────────┘     │  for private nodes
          └───────────────────────────┘
```

- All nodes are private (no public IPs)
- Cloud NAT provides outbound internet access (pull images, etc.)
- Only the app frontend/backend are exposed via public Ingress
- ArgoCD and Grafana use internal load balancers (accessible only inside VPC)

---

## How to Test Each Service

### Check Everything at Once
```bash
# Switch to the right cluster
gcloud container clusters get-credentials voyager-test --zone europe-west1-b --project voyager-test-487719
# or for prod:
gcloud container clusters get-credentials voyager-prod --region europe-west1 --project voyager-prod-487719

# Check all ArgoCD apps
kubectl get applications -n argocd

# Check all pods
kubectl get pods -A
```

### Individual Services

| Service | How to test |
|---------|-------------|
| **Backend** | `kubectl get pods -n sample-app -l app.kubernetes.io/name=voyager-backend` — should be Running. `kubectl logs -n sample-app -l app.kubernetes.io/name=voyager-backend` for logs. |
| **Frontend** | `kubectl get pods -n sample-app -l app.kubernetes.io/name=voyager-frontend` — should be Running. Check Ingress: `kubectl get ingress -n sample-app` |
| **ArgoCD** | `kubectl get pods -n argocd` — all pods Running. Access UI via port-forward: `kubectl port-forward svc/argocd-server -n argocd 8080:80` |
| **Prometheus** | `kubectl get pods -n monitoring -l app.kubernetes.io/name=prometheus` — check it's Running |
| **Grafana** | `kubectl port-forward svc/grafana -n monitoring 3000:80` then open localhost:3000 |
| **Loki** | `kubectl get pods -n monitoring -l app.kubernetes.io/name=loki` — check 2/2 Running |
| **Promtail** | `kubectl get pods -n monitoring -l app.kubernetes.io/name=promtail` — DaemonSet, one per node |
| **External DNS** | `kubectl get pods -n external-dns` — Running. Check logs: `kubectl logs -n external-dns -l app.kubernetes.io/name=external-dns` |
| **External Secrets** | `kubectl get pods -n external-secrets` — 3 pods Running. Verify: `kubectl get externalsecrets -A` and `kubectl get clustersecretstores` |
| **Postgres Exporter** | `kubectl get pods -n monitoring -l app.kubernetes.io/name=prometheus-postgres-exporter` — Running |
| **Database** | From backend pod: `kubectl exec -it deploy/voyager-backend -n sample-app -- wget -qO- http://localhost:8080/api/ping` |
| **DNS** | `dig backend.test-public.trave.lol` — should return an IP |
| **Ingress** | `kubectl get ingress -A` — check all have addresses assigned |

---

## File Structure Map

```
voyager/
├── terraform/                    # Infrastructure as Code
│   ├── shared/                   # Artifact Registry, IAM cross-project
│   ├── test/                     # Test env: VPC, GKE, DB, DNS, ArgoCD
│   └── prod/                     # Prod env: same resources, different vars
│
├── argocd/                       # GitOps app definitions
│   ├── test/applications/        # App-of-apps for test cluster
│   │   └── templates/            # One YAML per app (backend, grafana, etc.)
│   └── prod/applications/        # App-of-apps for prod cluster
│       └── templates/            # Same apps, prod-specific values
│
├── sample-app-main/              # The actual application
│   ├── backend/                  # Go API
│   │   ├── helm/                 # Helm chart (values.yaml, values-test.yaml, values-prod.yaml)
│   │   └── Dockerfile
│   └── frontend/                 # React app
│       ├── helm/                 # Helm chart
│       └── Dockerfile
│
├── .gitlab-ci.yml                # CI/CD pipeline definition
├── explain.md                    # This file
├── answer.md                     # Review question answers
└── README.md                     # Project overview
```

---

## Remaining Items / Known Gaps

These items from PROJECT.md are not yet fully implemented:

### 1. Prod DNS NS Delegation (Namecheap)
- **Status**: NOT DONE
- **Issue**: The `prod-public` Cloud DNS zone uses name servers `ns-cloud-b1..b4.googledomains.com`, but these NS records have **not been added at Namecheap** yet.
- **Fix**: Log into Namecheap → Advanced DNS → Add 4 NS records for host `prod-public` pointing to `ns-cloud-b1.googledomains.com` through `ns-cloud-b4.googledomains.com`.

### 2. Test Database Backups & PITR
- **Status**: NOT DONE
- **Issue**: PROJECT.md requires "point in time recovery and daily backups for test and prod" with "1 day of logs and 7 daily backups for test". Currently test DB has `backup_configuration { enabled = false }`.
- **Fix**: In `terraform/test/database.tf`, enable backups with PITR, 1-day transaction log retention, and 7 retained backups.

### 3. CI/CD Pipeline — ArgoCD Sync Feedback
- **Status**: PARTIALLY DONE
- **Issue**: PROJECT.md requires "Pipeline provides correct feedback about the deployment status (if ArgoCD refresh/sync fails, the pipeline should fail)". The current pipeline commits image tags to Git and relies on ArgoCD auto-sync, but **does not verify** whether ArgoCD actually succeeds.
- **Reason**: ArgoCD's load balancer is internal-only — GitLab.com shared runners cannot reach it directly.
- **Possible fix**: Install ArgoCD CLI in the pipeline, use `argocd app wait` after committing tags. Requires either: (a) exposing ArgoCD externally, (b) a self-hosted GitLab runner inside the VPC, or (c) a proxy/tunnel.

### 4. CI/CD Pipeline — Backend Tests
- **Status**: PARTIALLY DONE
- **Issue**: The `backend-test` stage runs `go build` and `go vet` but not `go test`. The test files in `sample-app-main/backend/tests/` require a running database, so they can't run easily in CI without a DB service container.
- **Impact**: Low — build and vet catch most issues. Integration tests need a database.

### 5. Grafana — Cloud Provider Dashboard
- **Status**: PARTIALLY DONE
- **Issue**: PROJECT.md requires a dashboard for "database metrics from cloud provider (e.g., storage bucket usage)". The Google Cloud Monitoring datasource is configured (`type: stackdriver`, `authenticationType: gce`) and the GKE SA has `monitoring.viewer` role. However, there is **no specific dashboard** importing Cloud Monitoring metrics.
- **Fix**: Add a Grafana dashboard JSON or gnetId that queries Cloud Monitoring for Cloud SQL metrics (CPU, memory, connections, storage).

### Summary Table

| # | Item | Status | Impact |
|---|------|--------|--------|
| 1 | Prod DNS NS delegation at Namecheap | Not done | Prod public URLs won't resolve |
| 2 | Test DB backups + PITR | Not done | No disaster recovery for test |
| 3 | CI/CD ArgoCD sync verification | Not done | Pipeline can't detect failed deployments |
| 4 | CI/CD `go test` in pipeline | Partial | Only build/vet, no integration tests |
| 5 | Grafana Cloud Monitoring dashboard | Partial | Datasource exists, no dashboard |
