# Voyager — Detailed Step-by-Step Roadmap (AWS)

> **Cloud Provider:** AWS (eu-north-1 / Stockholm)
> **Prior Work:** cloud-cartographer project (cost analysis, Helm charts, sample app familiarity)
> **Sample App:** Identical — Go/Fiber backend + React/Nginx frontend + PostgreSQL (same `go.mod`, same `docker-compose.yml`)

---

## Summary of Findings

| Question | Answer |
|----------|--------|
| Can cloud-cartographer be a starting point? | **Yes, strongly.** The Helm charts (backend + frontend) are directly reusable with modifications for cloud (Ingress, nodeSelector, External Secrets, multi-env values). The cost analysis docs provide AWS pricing you already validated. |
| Is the sample app the same? | **Yes, identical.** Same Go 1.24 + Fiber v2 backend, same React frontend, same `go.mod`, same `docker-compose.yml`, same DB schema. Zero application changes needed. |
| What can be reused from cloud-cartographer? | Helm chart structure (templates, helpers), cost estimates for sizing decisions, monitoring stack knowledge (Prometheus, Loki, Grafana, postgres-exporter), ArgoCD familiarity. |
| What must change? | `image.pullPolicy: Never` → `IfNotPresent` or `Always`, hardcoded DB creds → External Secrets, add Ingress templates, add nodeSelector/tolerations, add values-test.yaml + values-prod.yaml, add HPA, switch from Minikube to EKS. |

---

## Phase 0 — Landing Zone & Account Setup (Manual — Day 1 morning)

> **Goal:** 3 AWS accounts, security baseline, Terraform state bucket, domain ready.
> **Method:** AWS Console / CLI (intentionally NOT Terraform for bootstrap).

### Step 0.1 — AWS Organization & Accounts
- [ ] Create AWS Organization (if not exists) from root account
- [ ] Create 3 accounts under the organization:
  - `voyager-shared` — container registry, (optional GitLab)
  - `voyager-test` — test environment
  - `voyager-prod` — production environment
- [ ] Note each account ID for cross-account IAM later

### Step 0.2 — IAM Security Baseline (per account)
- [ ] Create IAM admin user in each account (do NOT use root for daily tasks)
- [ ] Enable MFA on root user (all 3 accounts)
- [ ] Enable MFA on admin users
- [ ] Create programmatic access (access key) for admin user — store securely
- [ ] Configure AWS CLI profiles:
  ```bash
  aws configure --profile voyager-shared
  aws configure --profile voyager-test
  aws configure --profile voyager-prod
  ```

### Step 0.3 — Billing Alerts
- [ ] In each account, go to **Billing → Budgets**
- [ ] Create budget alerts at 25%, 50%, 75% thresholds
- [ ] Set monthly budget (e.g., $200 test, $400 prod, $50 shared)
- [ ] Configure SNS topic + email notification for alerts

### Step 0.4 — Terraform State Bucket (per account)
- [ ] Create S3 bucket for Terraform state in each account:
  ```bash
  # Shared
  aws s3api create-bucket --bucket voyager-shared-tfstate --region eu-north-1 \
    --create-bucket-configuration LocationConstraint=eu-north-1 --profile voyager-shared
  aws s3api put-bucket-versioning --bucket voyager-shared-tfstate \
    --versioning-configuration Status=Enabled --profile voyager-shared
  
  # Repeat for voyager-test-tfstate and voyager-prod-tfstate
  ```
- [ ] Create DynamoDB table for state locking in each account:
  ```bash
  aws dynamodb create-table --table-name terraform-lock \
    --attribute-definitions AttributeName=LockID,AttributeType=S \
    --key-schema AttributeName=LockID,KeyType=HASH \
    --billing-mode PAY_PER_REQUEST --region eu-north-1 --profile voyager-shared
  ```

### Step 0.5 — Domain Name
- [ ] Register domain (or use existing) — Route 53 or third-party registrar
- [ ] If using external registrar: note the NS records you'll need to delegate later
- [ ] Document chosen domain: e.g., `voyager-example.com`

### Step 0.6 — Decision Documentation
- [ ] Write in README:
  - Why AWS (familiarity, EKS, cost analysis from cloud-cartographer)
  - Region: `eu-north-1` (Stockholm — low latency to EU, good pricing)
  - Cost-saving: small instances in test, no HA in test, spot instances where possible

---

## Phase 1 — GitLab Repository Setup (Day 1 afternoon)

> **Goal:** Monorepo on GitLab with proper structure.

### Step 1.1 — GitLab Account & Project
- [ ] Create GitLab account (if not exists)
- [ ] Create new project: `voyager`
- [ ] Set visibility: Private

### Step 1.2 — Repository Structure
- [ ] Create the following structure locally:
  ```
  voyager/
  ├── .gitlab-ci.yml
  ├── README.md
  ├── terraform/
  │   ├── shared/
  │   │   ├── main.tf
  │   │   ├── variables.tf
  │   │   ├── outputs.tf
  │   │   ├── ecr.tf
  │   │   ├── iam.tf
  │   │   └── provider.tf
  │   ├── test/
  │   │   ├── main.tf
  │   │   ├── variables.tf
  │   │   ├── outputs.tf
  │   │   ├── provider.tf
  │   │   ├── vpc.tf
  │   │   ├── eks.tf
  │   │   ├── rds.tf
  │   │   ├── dns.tf
  │   │   ├── helm.tf          # Only ArgoCD!
  │   │   ├── iam.tf
  │   │   ├── s3.tf
  │   │   └── secrets.tf
  │   └── prod/
  │       └── (same files as test, different variables)
  ├── argocd/
  │   ├── test/
  │   │   └── applications/
  │   │       ├── Chart.yaml
  │   │       ├── values.yaml
  │   │       └── templates/
  │   │           ├── backend.yaml
  │   │           ├── frontend.yaml
  │   │           ├── external-dns.yaml
  │   │           ├── external-secrets.yaml
  │   │           ├── prometheus.yaml
  │   │           ├── loki.yaml
  │   │           ├── promtail.yaml
  │   │           ├── grafana.yaml
  │   │           └── postgres-exporter.yaml
  │   └── prod/
  │       └── applications/
  │           └── (same templates, different values)
  ├── sample-app/
  │   ├── backend/
  │   │   ├── cmd/
  │   │   ├── packages/
  │   │   ├── tests/
  │   │   ├── Dockerfile
  │   │   ├── go.mod
  │   │   └── helm/
  │   │       ├── Chart.yaml
  │   │       ├── templates/
  │   │       │   ├── _helpers.tpl
  │   │       │   ├── deployment.yaml
  │   │       │   ├── service.yaml
  │   │       │   ├── ingress.yaml         # NEW
  │   │       │   └── external-secret.yaml # NEW
  │   │       ├── values.yaml
  │   │       ├── values-test.yaml
  │   │       └── values-prod.yaml
  │   └── frontend/
  │       ├── src/
  │       ├── public/
  │       ├── config/
  │       ├── Dockerfile
  │       ├── package.json
  │       └── helm/
  │           ├── Chart.yaml
  │           ├── templates/
  │           │   ├── _helpers.tpl
  │           │   ├── deployment.yaml
  │           │   ├── service.yaml
  │           │   ├── configmap.yaml
  │           │   └── ingress.yaml         # NEW
  │           ├── values.yaml
  │           ├── values-test.yaml
  │           └── values-prod.yaml
  └── docs/
      └── architecture-diagram.md
  ```

### Step 1.3 — Copy & Adapt from cloud-cartographer
- [ ] Copy `sample-app-main/` into `sample-app/` (backend + frontend source code — unchanged)
- [ ] Copy helm charts from `cloud-cartographer/helm-charts/` into `sample-app/backend/helm/` and `sample-app/frontend/helm/`
- [ ] Modify charts (details in Phase 10)
- [ ] Push initial commit to GitLab

---

## Phase 2 — Shared Account Infrastructure — Terraform (Day 2 morning)

> **Goal:** ECR repositories + cross-account IAM for image pulling.

### Step 2.1 — Terraform Provider & Backend (`terraform/shared/provider.tf`)
- [ ] Configure AWS provider for `voyager-shared` account
- [ ] Configure S3 backend for state:
  ```hcl
  terraform {
    backend "s3" {
      bucket         = "voyager-shared-tfstate"
      key            = "shared/terraform.tfstate"
      region         = "eu-north-1"
      dynamodb_table = "terraform-lock"
    }
  }
  ```

### Step 2.2 — ECR Repositories (`terraform/shared/ecr.tf`)
- [ ] Create ECR repository for backend: `voyager/backend`
- [ ] Create ECR repository for frontend: `voyager/frontend`
- [ ] Configure lifecycle policies (keep last 10 images, delete untagged after 7 days)
- [ ] Configure encryption (AES-256 default or KMS)
- [ ] Enable image scanning on push

### Step 2.3 — Cross-Account IAM (`terraform/shared/iam.tf`)
- [ ] Create ECR repository policy allowing test and prod accounts to pull images:
  ```hcl
  # Allow EKS node roles from test/prod accounts to pull
  data "aws_iam_policy_document" "ecr_cross_account" {
    statement {
      sid    = "AllowCrossAccountPull"
      effect = "Allow"
      principals {
        type        = "AWS"
        identifiers = [
          "arn:aws:iam::root",  # test account
          "arn:aws:iam::root",  # prod account
        ]
      }
      actions = [
        "ecr:GetDownloadUrlForLayer",
        "ecr:BatchGetImage",
        "ecr:BatchCheckLayerAvailability",
      ]
    }
  }
  ```

### Step 2.4 — Apply & Verify
- [ ] `terraform init && terraform plan && terraform apply`
- [ ] Verify ECR repos exist in AWS Console
- [ ] Test: build and push a test image to verify access

---

## Phase 3 — Network Foundation — Terraform (Day 2 afternoon → Day 3)

> **Goal:** VPC + subnets + NAT + security groups for test. Then replicate for prod.
> **Strategy:** Build test first, then copy to prod changing only variables.

### Step 3.1 — VPC Module (`terraform/test/vpc.tf`)
- [ ] Use community module: `terraform-aws-modules/vpc/aws`
- [ ] Configure:
  ```hcl
  module "vpc" {
    source  = "terraform-aws-modules/vpc/aws"
    version = "~> 5.0"

    name = "voyager-test-vpc"
    cidr = "10.0.0.0/16"

    azs             = ["eu-north-1a"]          # Single AZ for test (cost saving)
    private_subnets = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
    public_subnets  = ["10.0.101.0/24"]

    enable_nat_gateway   = true
    single_nat_gateway   = true               # Single NAT for test (cost saving)
    enable_dns_hostnames = true
    enable_dns_support   = true

    # EKS required tags
    public_subnet_tags = {
      "kubernetes.io/role/elb" = 1
    }
    private_subnet_tags = {
      "kubernetes.io/role/internal-elb" = 1
    }
  }
  ```

### Step 3.2 — Security Groups
- [ ] EKS cluster security group (control plane ↔ nodes)
- [ ] RDS security group (allow port 5432 from EKS nodes only)
- [ ] VPN security group (if implementing extra requirements)

### Step 3.3 — Replicate for Prod (`terraform/prod/vpc.tf`)
- [ ] Copy from test, change variables:
  - `azs = ["eu-north-1a", "eu-north-1b", "eu-north-1c"]` — multi-AZ
  - `single_nat_gateway = false` — one NAT per AZ for HA
  - CIDR: `10.1.0.0/16` (different range to avoid conflicts)
  - More subnets across AZs

### Step 3.4 — Apply & Verify
- [ ] `terraform apply` for test
- [ ] Verify VPC, subnets, NAT gateway, route tables in AWS Console
- [ ] (Prod will be applied later, after test is validated)

---

## Phase 4 — DNS Zones & TLS Certificates — Terraform (Day 3)

> **Goal:** Public + private DNS zones per environment, TLS certs via ACM.

### Step 4.1 — DNS Zones (`terraform/test/dns.tf`)
- [ ] Create public hosted zone: `test-public.voyager-example.com`
- [ ] Create private hosted zone: `test-private.voyager-example.com` (associated with VPC)
- [ ] If domain is registered externally: add NS delegation records at registrar

### Step 4.2 — TLS Certificates (`terraform/test/dns.tf` or `acm.tf`)
- [ ] Request ACM certificate for `*.test-public.voyager-example.com`
- [ ] Request ACM certificate for `*.test-private.voyager-example.com`
- [ ] DNS validation (add CNAME records automatically via Terraform)
- [ ] Wait for certificate validation

### Step 4.3 — Repeat for Prod
- [ ] Public zone: `prod-public.voyager-example.com`
- [ ] Private zone: `prod-private.voyager-example.com`
- [ ] ACM wildcards for both
- [ ] Root domain cert: `voyager-example.com` + `www.voyager-example.com` (for prod frontend)

### Step 4.4 — Apply & Verify
- [ ] Verify hosted zones in Route 53
- [ ] Verify certificates are `Issued` in ACM
- [ ] Note certificate ARNs for ALB/Ingress configuration later

---

## Phase 5 — EKS Cluster — Terraform (Day 3 → Day 4)

> **Goal:** Managed EKS cluster with 3 node groups. Private nodes only.

### Step 5.1 — EKS Cluster (`terraform/test/eks.tf`)
- [ ] Use community module: `terraform-aws-modules/eks/aws`
- [ ] Configure:
  ```hcl
  module "eks" {
    source  = "terraform-aws-modules/eks/aws"
    version = "~> 20.0"

    cluster_name    = "voyager-test"
    cluster_version = "1.31"     # or latest stable

    vpc_id     = module.vpc.vpc_id
    subnet_ids = module.vpc.private_subnets

    # Private cluster
    cluster_endpoint_private_access = true
    cluster_endpoint_public_access  = true   # Keep public for initial setup, lock down later

    eks_managed_node_groups = {
      main = {
        name          = "main"
        instance_types = ["t3.small"]
        min_size      = 1
        max_size      = 3
        desired_size  = 2
        labels = { "node-role" = "main" }
      }
      monitoring = {
        name          = "monitoring"
        instance_types = ["t3.medium"]
        min_size      = 1
        max_size      = 2
        desired_size  = 1
        labels = { "node-role" = "monitoring" }
        taints = [{
          key    = "dedicated"
          value  = "monitoring"
          effect = "NO_SCHEDULE"
        }]
      }
      tools = {
        name          = "tools"
        instance_types = ["t3.small"]
        min_size      = 1
        max_size      = 2
        desired_size  = 1
        labels = { "node-role" = "tools" }
        taints = [{
          key    = "dedicated"
          value  = "tools"
          effect = "NO_SCHEDULE"
        }]
      }
    }
  }
  ```

### Step 5.2 — IAM Roles for Service Accounts (IRSA)
- [ ] Create OIDC provider for EKS (usually done by the module)
- [ ] Create IAM roles for:
  - External DNS (Route 53 access)
  - External Secrets (Secrets Manager access)
  - Loki (S3 write for log storage)
  - AWS Load Balancer Controller (ALB management)
  - Grafana (CloudWatch read access)

### Step 5.3 — AWS Load Balancer Controller
- [ ] Install via Helm through Terraform (or include in ArgoCD app-of-apps)
- [ ] This is needed for Ingress → ALB mapping
- [ ] **Decision:** Install via Terraform Helm since it's a cluster-critical component (like ArgoCD)

### Step 5.4 — kubectl Access
- [ ] Configure kubeconfig:
  ```bash
  aws eks update-kubeconfig --name voyager-test --region eu-north-1 --profile voyager-test
  ```
- [ ] Verify: `kubectl get nodes` — should show 4 nodes (2 main + 1 monitoring + 1 tools)

### Step 5.5 — Prod Cluster Differences
- [ ] HA control plane (enabled by default in EKS — multi-AZ)
- [ ] Node groups spread across 3 AZs
- [ ] Larger sizing:
  - main: `t3.medium`, min=2, desired=3
  - monitoring: `t3.medium`, min=1, desired=2
  - tools: `t3.small`, min=1, desired=1

### Step 5.6 — Apply & Verify
- [ ] `terraform apply` (takes ~15 min for EKS)
- [ ] `kubectl get nodes` — verify 3 node groups with correct labels
- [ ] `kubectl get nodes --show-labels | grep node-role`
- [ ] Verify no public IPs on nodes

---

## Phase 6 — Managed PostgreSQL (RDS) — Terraform (Day 4)

> **Goal:** Private RDS PostgreSQL with secrets in AWS Secrets Manager.

### Step 6.1 — RDS Subnet Group & Security Group
- [ ] Create DB subnet group using private subnets
- [ ] Create security group: allow port 5432 from EKS node security group only

### Step 6.2 — Generate & Store Credentials
- [ ] Generate random password via Terraform `random_password` resource
- [ ] Store in AWS Secrets Manager:
  ```hcl
  resource "aws_secretsmanager_secret" "db_credentials" {
    name = "voyager-test/db-credentials"
  }
  resource "aws_secretsmanager_secret_version" "db_credentials" {
    secret_id     = aws_secretsmanager_secret.db_credentials.id
    secret_string = jsonencode({
      username = "voyager"
      password = random_password.db.result
      host     = module.rds.db_instance_address
      port     = 5432
      dbname   = "voyager"
    })
  }
  ```

### Step 6.3 — RDS Instance (`terraform/test/rds.tf`)
- [ ] Use community module: `terraform-aws-modules/rds/aws`
- [ ] Test configuration:
  ```hcl
  module "rds" {
    source  = "terraform-aws-modules/rds/aws"
    version = "~> 6.0"

    identifier = "voyager-test-db"

    engine         = "postgres"
    engine_version = "17"
    instance_class = "db.t4g.micro"      # Smallest for test

    allocated_storage     = 20
    max_allocated_storage = 50
    storage_type          = "gp3"

    db_name  = "voyager"
    username = "voyager"
    password = random_password.db.result

    multi_az = false                       # No HA for test (cost saving)

    vpc_security_group_ids = [aws_security_group.rds.id]
    db_subnet_group_name   = aws_db_subnet_group.main.name

    # Backups
    backup_retention_period = 7            # 7 days for test
    backup_window           = "03:00-04:00"

    # PITR
    # (enabled by default when backup_retention_period > 0)

    # No public access
    publicly_accessible = false

    # Encryption
    storage_encrypted = true
  }
  ```

### Step 6.4 — Private DNS Record
- [ ] Create Route 53 record in private zone:
  ```hcl
  resource "aws_route53_record" "db" {
    zone_id = aws_route53_zone.private.zone_id
    name    = "db.test-private.voyager-example.com"
    type    = "CNAME"
    ttl     = 300
    records = [module.rds.db_instance_address]
  }
  ```

### Step 6.5 — Prod Differences
- [ ] `instance_class = "db.t4g.small"` or `"db.t4g.medium"`
- [ ] `multi_az = true` — HA
- [ ] `backup_retention_period = 30`
- [ ] Larger storage allocation

### Step 6.6 — Apply & Verify
- [ ] `terraform apply`
- [ ] Verify RDS instance is running, no public IP
- [ ] Verify secret exists in Secrets Manager
- [ ] Verify DNS record resolves (from within VPC)

---

## Phase 7 — S3 Log Bucket — Terraform (Day 4)

> **Goal:** Storage bucket for logs with lifecycle policies.

### Step 7.1 — S3 Bucket (`terraform/test/s3.tf`)
- [ ] Create bucket: `voyager-test-logs`
- [ ] Enable versioning
- [ ] Enable server-side encryption (SSE-S3)
- [ ] Configure lifecycle policy:
  - Move to Glacier after 30 days (test) / 90 days (prod)
  - Delete after 90 days (test) / 365 days (prod)
- [ ] Block all public access
- [ ] Create bucket for Loki chunks: `voyager-test-loki-chunks`

### Step 7.2 — IAM Policy for Loki
- [ ] Create IAM policy allowing Loki to write to the S3 bucket
- [ ] Attach to IRSA role created in Phase 5

---

## Phase 8 — Install ArgoCD — Terraform Helm (Day 4 → Day 5)

> **Goal:** Install ArgoCD via Terraform Helm provider. This is the ONLY Helm chart Terraform installs.
> **After this point:** All other tools are installed via ArgoCD.

### Step 8.1 — Helm Provider Configuration (`terraform/test/helm.tf`)
- [ ] Configure Helm and Kubernetes providers using EKS cluster data:
  ```hcl
  provider "helm" {
    kubernetes {
      host                   = module.eks.cluster_endpoint
      cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority_data)
      exec {
        api_version = "client.authentication.k8s.io/v1beta1"
        command     = "aws"
        args        = ["eks", "get-token", "--cluster-name", module.eks.cluster_name]
      }
    }
  }
  ```

### Step 8.2 — ArgoCD Helm Release
- [ ] Install ArgoCD:
  ```hcl
  resource "helm_release" "argocd" {
    name             = "argocd"
    repository       = "https://argoproj.github.io/argo-helm"
    chart            = "argo-cd"
    version          = "7.7.x"    # pin to stable version
    namespace        = "argocd"
    create_namespace = true

    values = [file("${path.module}/values/argocd.yaml")]
  }
  ```
- [ ] ArgoCD values file — key settings:
  - `server.service.type: ClusterIP` (access via Ingress or port-forward)
  - Node selector: `node-role: tools`
  - Tolerations for `dedicated=tools:NoSchedule`
  - Resource limits appropriate for tools node

### Step 8.3 — ArgoCD App-of-Apps Bootstrap
- [ ] Create the root Application that points to `argocd/test/applications/` in the Git repo:
  ```hcl
  resource "helm_release" "argocd_apps" {
    name       = "argocd-apps"
    repository = "https://argoproj.github.io/argo-helm"
    chart      = "argocd-apps"
    namespace  = "argocd"

    values = [file("${path.module}/values/argocd-apps.yaml")]

    depends_on = [helm_release.argocd]
  }
  ```
- [ ] Or: create a Kubernetes manifest for the root Application via `kubectl apply`

### Step 8.4 — Verify
- [ ] `kubectl get pods -n argocd` — all pods running
- [ ] Get initial admin password:
  ```bash
  kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d
  ```
- [ ] Port-forward: `kubectl port-forward svc/argocd-server -n argocd 8080:443`
- [ ] Login and verify UI works

---

## Phase 9 — Observability Stack via ArgoCD (Day 5)

> **Goal:** Deploy Prometheus, Grafana, Loki, Promtail, postgres-exporter via ArgoCD app-of-apps.
> **Placement:** All on `monitoring` node group.

### Step 9.1 — ArgoCD Application Templates

For each tool, create an ArgoCD Application manifest in `argocd/test/applications/templates/`:

#### 9.1.1 — Prometheus (`prometheus.yaml`)
- [ ] Use chart: `kube-prometheus-stack` from `prometheus-community`
- [ ] Key values:
  - `nodeSelector: { node-role: monitoring }`
  - `tolerations: [{ key: dedicated, value: monitoring, effect: NoSchedule }]`
  - Retention: 15d (test), 30d (prod)
  - Storage: 10Gi PVC
  - Alert rules: node down, pod crash loop, high CPU/memory, DB connection failures
  - AlertManager config: webhook to Discord/Slack

#### 9.1.2 — Loki (`loki.yaml`)
- [ ] Use chart: `loki` from `grafana`
- [ ] Key values:
  - nodeSelector + tolerations for monitoring
  - S3 backend for chunks (using IRSA)
  - Retention: 7d (test), 30d (prod)

#### 9.1.3 — Promtail (`promtail.yaml`)
- [ ] Use chart: `promtail` from `grafana`
- [ ] Runs as DaemonSet (on all nodes, not just monitoring)
- [ ] Configure to push to Loki endpoint

#### 9.1.4 — Grafana (`grafana.yaml`)
- [ ] Use chart: `grafana` from `grafana`
- [ ] Key values:
  - nodeSelector + tolerations for monitoring
  - Admin password via secret
  - Datasources auto-provisioned:
    - Prometheus (URL: `http://prometheus-kube-prometheus-prometheus.monitoring:9090`)
    - Loki (URL: `http://loki.monitoring:3100`)
    - CloudWatch (using IRSA)
  - Dashboards auto-provisioned:
    - Kubernetes cluster metrics (ID: 6417 or 315)
    - Postgres metrics (ID: 9628)
    - Loki log browser
    - Node exporter (ID: 1860)
  - Ingress: `grafana.test-private.voyager-example.com`

#### 9.1.5 — Postgres Exporter (`postgres-exporter.yaml`)
- [ ] Use chart: `prometheus-postgres-exporter` from `prometheus-community`
- [ ] Key values:
  - nodeSelector + tolerations for monitoring
  - DB connection string from External Secrets (after Phase 9.2)
  - ServiceMonitor enabled (for Prometheus scraping)

### Step 9.2 — External Secrets (prerequisite for DB credentials)
- [ ] Create ArgoCD Application for External Secrets Operator
- [ ] Key values:
  - nodeSelector + tolerations for tools
  - IRSA service account
- [ ] Create `ClusterSecretStore` pointing to AWS Secrets Manager
- [ ] Create `ExternalSecret` resources for DB credentials

### Step 9.3 — External DNS
- [ ] Create ArgoCD Application for External DNS
- [ ] Key values:
  - nodeSelector + tolerations for tools
  - IRSA service account
  - `--source=ingress`
  - `--domain-filter=test-public.voyager-example.com`
  - `--domain-filter=test-private.voyager-example.com`
  - `--provider=aws`
  - `--policy=sync`

### Step 9.4 — Git Commit & Sync
- [ ] Commit all ArgoCD application templates + values files
- [ ] Push to GitLab
- [ ] In ArgoCD UI: verify apps appear and sync
- [ ] Or trigger sync via CLI: `argocd app sync <app-name>`

### Step 9.5 — Verify
- [ ] `kubectl get pods -n monitoring` — Prometheus, Grafana, Loki running
- [ ] `kubectl get pods -n tools` — External DNS, External Secrets running
- [ ] Port-forward Grafana: `kubectl port-forward svc/grafana -n monitoring 3000:80`
- [ ] Verify dashboards load with data
- [ ] Trigger a test alert — verify notification arrives in Discord/Slack

---

## Phase 10 — Sample Application Helm Charts & Deployment (Day 5 → Day 6)

> **Goal:** Adapt cloud-cartographer Helm charts for cloud deployment, deploy via ArgoCD.

### Step 10.1 — Backend Helm Chart Modifications

Starting from cloud-cartographer's backend chart, add/modify:

- [ ] **Add Ingress template** (`templates/ingress.yaml`):
  ```yaml
  {{- if .Values.ingress.enabled }}
  apiVersion: networking.k8s.io/v1
  kind: Ingress
  metadata:
    name: {{ include "sample-backend.fullname" . }}
    annotations:
      {{- toYaml .Values.ingress.annotations | nindent 4 }}
  spec:
    ingressClassName: alb
    tls:
      - hosts:
          - {{ .Values.ingress.host }}
    rules:
      - host: {{ .Values.ingress.host }}
        http:
          paths:
            - path: /
              pathType: Prefix
              backend:
                service:
                  name: {{ include "sample-backend.fullname" . }}
                  port:
                    number: {{ .Values.service.port }}
  {{- end }}
  ```
- [ ] **Add ExternalSecret template** (`templates/external-secret.yaml`):
  ```yaml
  apiVersion: external-secrets.io/v1beta1
  kind: ExternalSecret
  metadata:
    name: {{ include "sample-backend.fullname" . }}-db
  spec:
    refreshInterval: 1h
    secretStoreRef:
      name: aws-secrets-manager
      kind: ClusterSecretStore
    target:
      name: {{ include "sample-backend.fullname" . }}-db-credentials
    data:
      - secretKey: POSTGRES_USER
        remoteRef:
          key: {{ .Values.externalSecret.secretName }}
          property: username
      # ... repeat for password, host, port, dbname
  ```
- [ ] **Modify deployment.yaml**: reference the ExternalSecret-created Kubernetes Secret for env vars instead of hardcoded values
- [ ] **Add nodeSelector + tolerations**:
  ```yaml
  nodeSelector:
    node-role: main
  ```
- [ ] **Change `imagePullPolicy`**: `Never` → `IfNotPresent`
- [ ] **Add `imagePullSecrets`** (if ECR cross-account needs it)

### Step 10.2 — Frontend Helm Chart Modifications
- [ ] **Add Ingress template** (similar to backend)
- [ ] **Update configmap.yaml**: `backendUrl` should point to backend's internal service or public URL
- [ ] **Add nodeSelector**: `node-role: main`
- [ ] **Change `imagePullPolicy`**: `Never` → `IfNotPresent`

### Step 10.3 — Values Files (per environment)

**`values-test.yaml`** (backend):
```yaml
replicaCount: 1
image:
  repository: <shared-account-id>.dkr.ecr.eu-north-1.amazonaws.com/voyager/backend
  tag: latest
  pullPolicy: IfNotPresent
ingress:
  enabled: true
  host: backend.test-public.voyager-example.com
  annotations:
    alb.ingress.kubernetes.io/scheme: internet-facing
    alb.ingress.kubernetes.io/certificate-arn: <acm-cert-arn>
externalSecret:
  secretName: voyager-test/db-credentials
env:
  CLIENT_URL: "https://frontend.test-public.voyager-example.com"
  SERVER_PORT: ":8080"
  JWT_KEY: "secretive"           # Move to Secrets Manager ideally
  RUN_MIGRATION: "true"
```

**`values-prod.yaml`** (backend):
```yaml
replicaCount: 3
image:
  repository: <shared-account-id>.dkr.ecr.eu-north-1.amazonaws.com/voyager/backend
  tag: latest
ingress:
  host: backend.prod-public.voyager-example.com
externalSecret:
  secretName: voyager-prod/db-credentials
env:
  CLIENT_URL: "https://www.voyager-example.com"
```

**`values-test.yaml`** (frontend):
```yaml
replicaCount: 1
image:
  repository: <shared-account-id>.dkr.ecr.eu-north-1.amazonaws.com/voyager/frontend
  tag: latest
ingress:
  enabled: true
  host: frontend.test-public.voyager-example.com
backendUrl: "https://backend.test-public.voyager-example.com"
```

**`values-prod.yaml`** (frontend):
```yaml
replicaCount: 3
ingress:
  host: www.voyager-example.com        # Root domain for prod
backendUrl: "https://backend.prod-public.voyager-example.com"
```

### Step 10.4 — ArgoCD Applications for Sample App
- [ ] Create `argocd/test/applications/templates/backend.yaml`:
  ```yaml
  apiVersion: argoproj.io/v1alpha1
  kind: Application
  metadata:
    name: backend
    namespace: argocd
  spec:
    project: default
    source:
      repoURL: https://gitlab.com/<user>/voyager.git
      targetRevision: main
      path: sample-app/backend/helm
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
- [ ] Create similar for frontend

### Step 10.5 — Deploy & Verify
- [ ] Push to GitLab
- [ ] ArgoCD syncs automatically (or trigger manually)
- [ ] `kubectl get pods -n sample-app` — backend and frontend running
- [ ] `kubectl get ingress -n sample-app` — ALB created
- [ ] Wait for External DNS to create Route 53 records
- [ ] Test: `curl https://frontend.test-public.voyager-example.com`
- [ ] Test: register, login, logout in browser

---

## Phase 11 — CI/CD Pipeline — GitLab CI (Day 7)

> **Goal:** Full pipeline: test → build → push → deploy test → manual approve → deploy prod.

### Step 11.1 — GitLab CI Variables
- [ ] In GitLab → Settings → CI/CD → Variables, add:
  - `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` (for ECR push — shared account)
  - `AWS_ACCOUNT_ID` (shared account)
  - `ARGOCD_AUTH_TOKEN` (created in ArgoCD for CI)
  - `ARGOCD_SERVER` (ArgoCD endpoint — could be internal via runner in VPC)
  - `KUBE_CONFIG` (if needed)

### Step 11.2 — ArgoCD Token for CI
- [ ] In ArgoCD, create a project-scoped token:
  ```bash
  argocd account generate-token --account gitlab-ci
  ```
- [ ] Or create an ArgoCD account with API access and limited permissions

### Step 11.3 — `.gitlab-ci.yml`
```yaml
stages:
  - test
  - build
  - deploy-test
  - approve
  - deploy-prod

variables:
  ECR_REGISTRY: "${AWS_ACCOUNT_ID}.dkr.ecr.eu-north-1.amazonaws.com"
  BACKEND_IMAGE: "${ECR_REGISTRY}/voyager/backend"
  FRONTEND_IMAGE: "${ECR_REGISTRY}/voyager/frontend"

# --- TEST STAGE ---
backend-test:
  stage: test
  image: golang:1.24
  script:
    - cd sample-app/backend
    - go test ./tests/... -v
  only:
    - main
    - merge_requests

# --- BUILD STAGE ---
build-backend:
  stage: build
  image: docker:latest
  services:
    - docker:dind
  before_script:
    - apk add --no-cache aws-cli
    - aws ecr get-login-password --region eu-north-1 | docker login --username AWS --password-stdin $ECR_REGISTRY
  script:
    - docker build -t $BACKEND_IMAGE:$CI_COMMIT_SHORT_SHA -t $BACKEND_IMAGE:latest sample-app/backend/
    - docker push $BACKEND_IMAGE:$CI_COMMIT_SHORT_SHA
    - docker push $BACKEND_IMAGE:latest
  only:
    - main

build-frontend:
  stage: build
  image: docker:latest
  services:
    - docker:dind
  before_script:
    - apk add --no-cache aws-cli
    - aws ecr get-login-password --region eu-north-1 | docker login --username AWS --password-stdin $ECR_REGISTRY
  script:
    - docker build -t $FRONTEND_IMAGE:$CI_COMMIT_SHORT_SHA -t $FRONTEND_IMAGE:latest sample-app/frontend/
    - docker push $FRONTEND_IMAGE:$CI_COMMIT_SHORT_SHA
    - docker push $FRONTEND_IMAGE:latest
  only:
    - main

# --- DEPLOY TEST ---
deploy-test:
  stage: deploy-test
  image: argoproj/argocd:latest
  script:
    - argocd app set backend --parameter image.tag=$CI_COMMIT_SHORT_SHA --server $ARGOCD_SERVER --auth-token $ARGOCD_AUTH_TOKEN --grpc-web
    - argocd app set frontend --parameter image.tag=$CI_COMMIT_SHORT_SHA --server $ARGOCD_SERVER --auth-token $ARGOCD_AUTH_TOKEN --grpc-web
    - argocd app sync backend --server $ARGOCD_SERVER --auth-token $ARGOCD_AUTH_TOKEN --grpc-web --timeout 300
    - argocd app sync frontend --server $ARGOCD_SERVER --auth-token $ARGOCD_AUTH_TOKEN --grpc-web --timeout 300
    - argocd app wait backend --server $ARGOCD_SERVER --auth-token $ARGOCD_AUTH_TOKEN --grpc-web --timeout 300 --health
    - argocd app wait frontend --server $ARGOCD_SERVER --auth-token $ARGOCD_AUTH_TOKEN --grpc-web --timeout 300 --health
  only:
    - main

# --- MANUAL APPROVAL ---
approve-prod:
  stage: approve
  script:
    - echo "Approved for production deployment"
  when: manual
  allow_failure: false
  only:
    - main

# --- DEPLOY PROD ---
deploy-prod:
  stage: deploy-prod
  image: argoproj/argocd:latest
  script:
    - argocd app set backend-prod --parameter image.tag=$CI_COMMIT_SHORT_SHA --server $ARGOCD_PROD_SERVER --auth-token $ARGOCD_PROD_AUTH_TOKEN --grpc-web
    - argocd app set frontend-prod --parameter image.tag=$CI_COMMIT_SHORT_SHA --server $ARGOCD_PROD_SERVER --auth-token $ARGOCD_PROD_AUTH_TOKEN --grpc-web
    - argocd app sync backend-prod --server $ARGOCD_PROD_SERVER --auth-token $ARGOCD_PROD_AUTH_TOKEN --grpc-web --timeout 300
    - argocd app sync frontend-prod --server $ARGOCD_PROD_SERVER --auth-token $ARGOCD_PROD_AUTH_TOKEN --grpc-web --timeout 300
    - argocd app wait backend-prod --server $ARGOCD_PROD_SERVER --auth-token $ARGOCD_PROD_AUTH_TOKEN --grpc-web --timeout 300 --health
    - argocd app wait frontend-prod --server $ARGOCD_PROD_SERVER --auth-token $ARGOCD_PROD_AUTH_TOKEN --grpc-web --timeout 300 --health
  needs:
    - approve-prod
  only:
    - main
```

### Step 11.4 — Rollback Plan
- [ ] Document rollback procedure:
  ```bash
  # Option 1: ArgoCD rollback
  argocd app rollback <app-name> <revision>
  
  # Option 2: Re-deploy previous image tag
  argocd app set backend --parameter image.tag=<previous-sha>
  argocd app sync backend
  
  # Option 3: CI pipeline rollback job
  # Add a manual "rollback" stage that deploys the previous known-good tag
  ```
- [ ] Add rollback stage to `.gitlab-ci.yml` (manual trigger)

### Step 11.5 — Verify Pipeline
- [ ] Push a commit to `main`
- [ ] Verify: tests run → images built + pushed to ECR → test deployed → manual gate → prod deployed
- [ ] Verify: pipeline fails if ArgoCD sync fails (misconfigure intentionally to test)

---

## Phase 12 — Production Environment (Day 8)

> **Goal:** Apply the same Terraform to prod with HA variables.

### Step 12.1 — Terraform Prod
- [ ] Copy `terraform/test/*.tf` to `terraform/prod/`
- [ ] Update `variables.tf` / `terraform.tfvars`:
  - Multi-AZ VPC (3 AZs)
  - 3 NAT gateways (one per AZ)
  - EKS HA (default)
  - Node groups across multiple AZs, larger sizes
  - RDS Multi-AZ
  - Longer backup retention (30 days)
  - Prod DNS zones
- [ ] `terraform init && terraform plan && terraform apply`

### Step 12.2 — ArgoCD on Prod Cluster
- [ ] Install ArgoCD via Terraform Helm (same as test)
- [ ] Bootstrap app-of-apps pointing to `argocd/prod/applications/`
- [ ] All monitoring + tools deploy automatically

### Step 12.3 — Deploy Sample App to Prod
- [ ] ArgoCD syncs from `argocd/prod/applications/` (using `values-prod.yaml`)
- [ ] Verify: `https://www.voyager-example.com` loads the frontend
- [ ] Test: register, login, logout

### Step 12.4 — Verify HA
- [ ] `kubectl get nodes -o wide` — nodes in multiple AZs
- [ ] RDS: verify Multi-AZ in console
- [ ] Test resilience: terminate a node, verify pods reschedule

---

## Phase 13 — VPN & Access Lockdown (Day 9 — Extra Requirement)

> **Goal:** Make everything private except prod frontend. Access via VPN.

### Step 13.1 — VPN Setup
- [ ] **Option A:** AWS Client VPN (managed, ~$0.10/hr per connection)
- [ ] **Option B:** WireGuard on EC2 (cheaper, more control)
  - Launch small EC2 in public subnet
  - Install WireGuard
  - Configure peers
  - Route traffic to VPC CIDR

### Step 13.2 — Switch to Internal Load Balancers
- [ ] All services except prod frontend: change Ingress annotation:
  ```yaml
  alb.ingress.kubernetes.io/scheme: internal
  ```
- [ ] Prod frontend remains `internet-facing`

### Step 13.3 — Private DNS Resolution
- [ ] Configure VPN to push DNS servers (VPC DNS resolver: `10.0.0.2`)
- [ ] Now `argocd.test-private.voyager-example.com` resolves only inside VPN/VPC

### Step 13.4 — Disable Public EKS Endpoint
- [ ] `cluster_endpoint_public_access = false`
- [ ] Access kubectl only through VPN or bastion

### Step 13.5 — Verify
- [ ] Without VPN: `nslookup argocd.test-private.voyager-example.com` → fails
- [ ] With VPN: resolves and accessible
- [ ] Prod frontend: accessible without VPN

---

## Phase 14 — Cost Optimization & Documentation (Day 10)

> **Goal:** Finalize cost strategy, document everything, prepare for review.

### Step 14.1 — Cost Optimization Checklist
- [ ] Test environment:
  - Small instances (`t3.small`, `t3.micro`)
  - Single AZ, single NAT gateway
  - No HA for RDS
  - Spot instances for non-critical node groups (monitoring, tools)
  - Short backup retention (7 days)
- [ ] Prod environment:
  - Reserved Instances or Savings Plans for steady-state workloads
  - Multi-AZ (required for HA)
  - Longer retention
- [ ] Lifecycle policies on ECR (delete old images)
- [ ] Lifecycle policies on S3 (move to Glacier, expire)
- [ ] Destroy/recreate automation:
  ```yaml
  # .gitlab-ci.yml — manual destroy job for test
  destroy-test:
    stage: cleanup
    script:
      - cd terraform/test && terraform destroy -auto-approve
    when: manual
    only:
      - main
  ```

### Step 14.2 — Architecture Diagram
- [ ] Create diagram showing:
  - 3 AWS accounts (shared, test, prod)
  - VPC layout (subnets, NAT, load balancers)
  - EKS cluster (3 node groups)
  - RDS (private, PITR)
  - ArgoCD flow (Git → ArgoCD → K8s)
  - CI/CD pipeline flow
  - Monitoring stack
  - DNS zones (public + private)
  - VPN access path
- [ ] Tools: draw.io, Lucidchart, or Mermaid in Markdown

### Step 14.3 — README Documentation
- [ ] Project overview
- [ ] Architecture diagram
- [ ] Setup & installation instructions
- [ ] Usage guide
- [ ] Cost optimization decisions
- [ ] Rollback procedures
- [ ] Destroy/rebuild procedures

### Step 14.4 — Review Preparation
- [ ] Practice explaining:
  - Why AWS? (familiarity, EKS maturity, pricing validated in cloud-cartographer)
  - Why separate accounts? (blast radius, billing isolation, least privilege)
  - Why NAT? (private nodes need outbound internet for image pulls, updates)
  - Why no public IPs? (reduced attack surface)
  - HA vs cost tradeoffs (test = disposable, prod = resilient)
  - GitOps model (ArgoCD watches Git, declarative, audit trail)
  - External Secrets vs hardcoded (zero secrets in Git, rotation support)
  - External DNS (automatic DNS, no manual record management)
- [ ] Prepare demo flow:
  1. Push code change → pipeline runs
  2. Test auto-deploys
  3. Manual approve → prod deploys
  4. Show Grafana dashboards (cluster metrics, logs, DB metrics)
  5. Trigger Prometheus alert → show notification
  6. Demonstrate rollback
  7. Show DNS auto-creation (add subdomain to Ingress)

---

## Quick Reference — What to Reuse from cloud-cartographer

| Asset | Reuse? | Changes Needed |
|-------|--------|----------------|
| Sample app source code | ✅ Copy as-is | None — identical app |
| Backend Helm chart | ✅ Copy & adapt | Add Ingress, ExternalSecret, nodeSelector, fix imagePullPolicy |
| Frontend Helm chart | ✅ Copy & adapt | Add Ingress, nodeSelector, fix imagePullPolicy |
| Cost analysis docs | 📖 Reference | Use AWS pricing from your analysis for sizing decisions |
| setup.sh | ❌ Not needed | Was for Minikube, replaced by Terraform + ArgoCD |
| Load test scripts | 🔧 Optional | Could reuse for validating cloud deployment |

---

## Daily Summary

| Day | Major Deliverables |
|-----|-------------------|
| **1** | AWS accounts, IAM, MFA, billing alerts, TF state buckets, domain, GitLab repo |
| **2** | ECR repos (shared), VPC + networking (test) |
| **3** | DNS zones, TLS certs, EKS cluster (test) |
| **4** | RDS (test), S3 logs, ArgoCD installed |
| **5** | Monitoring stack (Prometheus/Grafana/Loki), External Secrets, External DNS, sample app deployed to test |
| **6** | Refine sample app deployment, verify end-to-end test env works |
| **7** | CI/CD pipeline (GitLab CI), verify auto-deploy + manual approval |
| **8** | Prod environment (Terraform apply), prod deployment |
| **9** | VPN, access lockdown, internal load balancers |
| **10** | Documentation, architecture diagram, cost optimization, review prep |

---

## Critical Success Criteria (Review Checklist)

- [ ] Push code → auto deploy to test ✔
- [ ] Manual approve → deploy to prod ✔
- [ ] See metrics + logs in Grafana ✔
- [ ] Rollback a version ✔
- [ ] Access tools only through VPN (extra) ✔
- [ ] Explain every cost decision ✔
- [ ] No secrets in Git ✔
- [ ] Private nodes, private DB ✔
- [ ] HA in prod, no HA in test ✔
- [ ] External DNS auto-creates records ✔
