

🚀 Voyager Project Roadmap (Step-by-Step)
🧭 Phase 0 — Choose Cloud & Define Strategy (½ day)

Pick ONE provider and stick with it:

Amazon Web Services

Google Cloud

Microsoft Azure

Decision Output (write in README):

Why you chose it (pricing, familiarity, free tier, etc.)

Region to use

Cost-saving assumptions (small instances, no HA in test)

🏗️ Phase 1 — Landing Zone (Manual Setup First)

This is intentionally not Terraform. In real life, bootstrap is manual.

Create Accounts / Projects

You need 3 isolated environments:

Account	Purpose
shared	registry + (optional) GitLab
test	non-HA infra
prod	HA infra
Configure Security Baseline

Admin user (NO root usage)

MFA enabled

Billing alerts (25/50/75%)

Create Terraform state bucket

📌 This satisfies many review checklist security questions.

📦 Phase 2 — Monorepo Setup (Git First)

Create repository in:

GitLab

Use This Structure
repo/
 ├── terraform/
 ├── argocd/
 ├── sample-app/
 ├── charts/
 └── .gitlab-ci.yml


Do NOT over-split repos — assignment requires monorepo.

🌐 Phase 3 — Shared Account Infrastructure (Terraform)

Deploy ONLY reusable services here.

Build With Terraform:

Container registry (ECR / Artifact Registry / ACR)

IAM roles allowing test/prod clusters to pull images

(Optional bonus) self-hosted GitLab VM

This account must contain zero runtime workloads.

🌍 Phase 4 — Network Foundation (Terraform test → then prod)

Build test first, then copy to prod using variables.

Create:

VPC (10.0.0.0/16)

Private subnets

NAT Gateway

Firewall / Security groups

Private DNS zone

Public DNS zone

📌 You must be able to explain:

Why NAT is needed → outbound internet for private nodes.

☸️ Phase 5 — Kubernetes Cluster (Core of Project)

Create managed Kubernetes:

EKS / GKE / AKS (standard mode ONLY)

Required Node Pools
Node Pool	Runs
main	application
monitoring	Prometheus/Loki/Grafana
tools	ArgoCD/ExternalDNS

Production must be multi-AZ + HA.
Test should be single-AZ to save money.

🔐 Phase 6 — Secrets & DNS Automation

Install via Helm + ArgoCD later, but IAM must exist now.

You will need:

External Secrets → pulls DB password from cloud secret manager

External DNS → auto-creates records

🚦 Phase 7 — Install GitOps Engine (Only Helm allowed via Terraform)

Install:

Argo CD

Terraform may install ArgoCD Helm chart only.

After this → Terraform must never install apps again.

📊 Phase 8 — Observability Stack (via ArgoCD App-of-Apps)

Deploy using Helm through ArgoCD:

Prometheus

Grafana

Loki

Place them in monitoring node pool using nodeSelectors.

Configure:

dashboards auto-provisioned

alerts → Slack/Discord/email

Postgres exporter enabled

🗄️ Phase 9 — Managed PostgreSQL (Terraform)

Create:

RDS / Cloud SQL / Azure DB

Private only (no public IP)

HA only in prod

PITR + backups enabled

Credentials stored in Secret Manager

Expose internally as:

db.test-private.example.com

🧩 Phase 10 — Deploy Sample Application (Helm Charts)

Create TWO reusable Helm charts:

frontend-chart/
backend-chart/


Same chart → different values files:

values-test.yaml
values-prod.yaml


Deploy via ArgoCD into:

sample-app namespace


DNS must auto-create:

frontend.test-public.example.com

🔁 Phase 11 — CI/CD Pipeline

Implement pipeline in GitLab:

Stages:

test → build → push image → update chart → deploy to test → manual approval → deploy to prod


Pipeline must:

Build Docker images

Push to shared registry

Trigger ArgoCD sync

Fail if sync fails

Allow rollback

🔒 Phase 12 — Lock Down Access

Make EVERYTHING private except prod frontend.

Add:

VPN (WireGuard or managed VPN)

Internal load balancers

Private DNS resolution

Now tools like:

argocd.test-private.example.com


only work inside VPN.

💰 Phase 13 — Cost Optimization (You will be asked!)

Implement:

Small instances in test

No HA in test

Lifecycle cleanup policies

Destroy/recreate automation

You must explain:

“Test is disposable, prod is resilient.”

🗓️ Suggested Timeline (Realistic)
Day	Goal
1	Landing zone + repo
2	Shared account + registry
3	Network + test cluster
4	ArgoCD + monitoring
5	Database + secrets
6	Deploy sample app
7	CI/CD
8	Prod environment
9	VPN + hardening
10	Documentation + diagrams
✅ What “Done” Looks Like

You can:

✔ Push code → auto deploy to test
✔ Approve → deploy to prod
✔ See metrics + logs
✔ Rollback version
✔ Access tools only through VPN
✔ Explain every cost decision

📌 Most Important Rule

This is NOT about writing YAML.

It is about proving you understand:

environment separation

blast radius control

cost vs availability tradeoffs

GitOps deployment model

secure cloud networking