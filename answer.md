# Review Questions & Answers

## 1. Student can explain reasoning behind choosing the specific cloud provider

**Answer:** We chose **Google Cloud Platform (GCP)** for these reasons:
- **$300 free credits for 90 days** — covers the entire project cost (estimated ~$200-300/month)
- **One free zonal GKE control plane** — used for the test cluster, saving ~$73/month
- **Simpler IAM model** — GCP projects act as natural account boundaries (shared, test, prod)
- **Native Workload Identity** — no need to manage service account keys for pod-level auth (External Secrets, External DNS, Loki all use it)
- **Good Terraform module ecosystem** — official `terraform-google-modules` for VPC, GKE, NAT
- **Tight integration** between GKE, Cloud SQL, Secret Manager, Cloud DNS, and Artifact Registry

---

## 2. Student can explain the cost optimization strategies used for cloud resources

**Answer:**
- **Test cluster is zonal (single zone)** → free GKE control plane (saves ~$73/month)
- **Prod cluster uses on-demand nodes**, test uses **spot/preemptible nodes** (~60-80% cheaper)
- **Test DB uses `db-f1-micro`** (smallest, ~$7/month), prod uses `db-custom-1-3840` (smallest HA-capable)
- **Test DB has no HA**, prod is `REGIONAL` (HA)
- **Test DB has backups disabled** to save cost; prod has 30-day backup retention + 7-day PITR
- **Artifact Registry lifecycle policies** — keep last 10 tagged images, delete untagged after 7 days
- **GCS log buckets** — auto-delete after 7 days
- **Monitoring node pool `min_count=0`** in prod — autoscaler can scale to 0 when not needed
- **Small disk sizes** — 20-30GB per node, 10GB for DB
- **Single NAT gateway** per VPC instead of one per subnet

---

## 3. Student can explain what is least privilege principle and why it is important

**Answer:** The **principle of least privilege** means giving users and services only the minimum permissions they need to do their job — nothing more.

**Why it matters:**
- Limits the damage if credentials are compromised (blast radius reduction)
- Prevents accidental changes to resources outside scope
- Required for compliance and audit trails

**How we apply it:**
- GKE node SA only has: `logging.logWriter`, `monitoring.metricWriter`, `monitoring.viewer`, `stackdriver.resourceMetadata.writer`, `artifactregistry.reader`
- External Secrets SA only has: `secretmanager.secretAccessor`
- External DNS SA only has: `dns.admin` (scoped to its project)
- Loki SA only has: `storage.objectUser` (scoped to its log bucket)
- Terraform uses a dedicated `terraform-admin` service account, not the owner account

---

## 4. Separate user for administrative tasks exists / Why root user must not be used

**Answer:** A dedicated **`terraform-admin` service account** is used for all infrastructure operations. The root/owner Google account is only used for initial project setup and billing.

**Why:**
- Root accounts have unrestricted access — a mistake could affect billing, delete projects, or expose data
- Service accounts can be revoked or rotated without losing account access
- Audit logs clearly show which identity made each change
- MFA is enabled on the personal Google account for additional security

---

## 5. Student can explain benefits and drawbacks of separate accounts/projects

**Answer:**

| Benefit | Explanation |
|---------|-------------|
| **Blast radius isolation** | A misconfiguration in test cannot affect prod |
| **Independent IAM** | Different teams can have different access per environment |
| **Billing clarity** | Each project shows its own costs |
| **Quota separation** | Test hitting quota limits doesn't block prod |

| Drawback | Explanation |
|----------|-------------|
| **More complexity** | Managing 3 projects, cross-project IAM, state files |
| **Cross-project networking** | Artifact Registry needs IAM grants for each consumer project |
| **Higher overhead** | Some resources are duplicated (VPC, NAT, etc.) |

---

## 6. Student can explain why NAT gateway is needed and how it works

**Answer:** Our GKE nodes have **no public IP addresses** (private cluster). But they still need outbound internet access to:
- Pull Docker images from Artifact Registry
- Download Helm charts from public repos
- Reach external APIs

**How Cloud NAT works:**
- It sits at the VPC level, attached to a Cloud Router
- When a private node makes an outbound connection, NAT translates its private IP to a public IP
- Return traffic is mapped back to the original private IP
- No inbound initiation possible — only outbound-initiated connections
- Fully managed by GCP — no VM to maintain

---

## 7. Student can explain the difference between internal and external load balancers

**Answer:**

| Feature | External LB | Internal LB |
|---------|------------|-------------|
| **Accessible from** | Internet (public) | Only inside VPC |
| **Use case** | Frontend, backend APIs for users | ArgoCD, Grafana (admin tools) |
| **IP type** | Public IP | Private IP (e.g., 10.0.0.18) |

**In our setup:**
- **External LBs**: GCE Ingress for frontend (`www.trave.lol`) and backend (`backend.prod-public.trave.lol`)
- **Internal LBs**: ArgoCD server (`10.0.0.18`), Grafana (monitoring access)

This follows the security principle: only expose what needs to be public.

---

## 8. Student can explain High Availability (HA), its benefits and drawbacks

**Answer:** **HA** means your service stays running even when part of the infrastructure fails.

**How we implement it:**
- **Prod GKE**: Regional cluster across 3 availability zones (europe-west1-b, c, d) — if one zone goes down, pods reschedule to others
- **Prod DB**: `REGIONAL` availability type — automatic failover to standby in another zone
- **Test has NO HA** — single zone, to save cost (test downtime is acceptable)

| Benefit | Drawback |
|---------|----------|
| Survives zone failures | Costs more (2-3x for DB, more nodes) |
| Better uptime SLA | More complex networking |
| Required for production | Overkill for test environments |

---

## 9. Student can explain benefits and drawbacks of not using public IPs for nodes

**Answer:**

| Benefit | Drawback |
|---------|----------|
| Nodes cannot be reached from internet — smaller attack surface | Need NAT gateway for outbound access (extra cost ~$32/month) |
| No exposed SSH ports or services | Debugging requires kubectl (no direct SSH) |
| Compliant with security best practices | Port-forwarding needed to access internal services |

**How we access the cluster:** `kubectl` is authorized via `master_authorized_networks` which allows only our admin IP.

---

## 10. Student can explain benefits and drawbacks of using private and public DNS zones

**Answer:**

**Public DNS zone** (`test-public.trave.lol`, `prod-public.trave.lol`):
- Resolvable by anyone on the internet
- Used for user-facing services: frontend, backend API
- Records created automatically by External DNS

**Private DNS zone** (`test-private.trave.lol`, `prod-private.trave.lol`):
- Only resolvable inside the VPC
- Used for internal services: database (`db.prod-private.trave.lol`)
- Prevents exposing internal endpoint information

| Benefit | Drawback |
|---------|----------|
| Internal services hidden from internet | Need VPN to resolve private names from outside |
| Clean separation of public vs private endpoints | More zones to manage |
| Database never advertised publicly | |

---

## 11. Student can explain what TLS certificates are and why they are used

**Answer:** TLS (Transport Layer Security) certificates provide:
1. **Encryption** — data between browser and server is encrypted (HTTPS)
2. **Authentication** — proves the server is who it claims to be
3. **Integrity** — ensures data wasn't tampered with in transit

We use **Google-managed wildcard certificates** (e.g., `*.test-public.trave.lol`) via Certificate Manager. These auto-renew and cover all subdomains under each zone.

---

## 12. Student can explain the difference between point in time recovery and daily backups

**Answer:**

| Feature | Daily Backup | Point-in-Time Recovery (PITR) |
|---------|-------------|-------------------------------|
| **What it saves** | Full DB snapshot once per day | Continuous transaction logs |
| **Recovery granularity** | Restore to the backup time only | Restore to any second within retention |
| **Data loss** | Up to 24 hours of data | Seconds of data at most |
| **Use case** | "Restore yesterday's data" | "Restore to 2 minutes before the bad query" |

**Our config:**
- Prod: Daily backups retained for 30 days + PITR with 7-day transaction log retention
- Test: No backups (cost saving, test data is disposable)

---

## 13. Student can explain why ArgoCD is used and how it works

**Answer:** ArgoCD implements **GitOps** — the Git repository is the single source of truth for what should run in the cluster.

**How it works:**
1. ArgoCD watches a Git repository
2. It compares the desired state (Helm charts in Git) with actual state (what's running in the cluster)
3. If they differ, ArgoCD syncs — applies the changes to make actual match desired
4. `selfHeal: true` means if someone manually changes something, ArgoCD reverts it

**Why ArgoCD:**
- Declarative deployments — no imperative `kubectl apply` scripts
- Full audit trail — every change is a Git commit
- Rollback = revert a Git commit
- App-of-Apps pattern manages all services from one parent Application

---

## 14. Student can explain why External Secrets is used and how it works

**Answer:** External Secrets bridges cloud provider secret stores and Kubernetes Secrets.

**Flow:**
1. Terraform stores DB password in GCP Secret Manager
2. `ClusterSecretStore` resource configures the connection (using Workload Identity)
3. `ExternalSecret` resource says "pull secret `voyager-prod-db-password` and create a K8s Secret"
4. The operator syncs the secret periodically
5. Backend pod reads the K8s Secret as environment variables

**Why:** Keeps secrets out of Git. Secrets are centrally managed in Secret Manager and auto-synced to the cluster.

---

## 15. Student can explain why External DNS is used and what it does

**Answer:** External DNS watches Kubernetes Ingress resources and **automatically creates DNS records** in Cloud DNS.

**Example:** When we deploy an Ingress with `host: frontend.test-public.trave.lol`, External DNS:
1. Sees the new Ingress
2. Gets the load balancer IP
3. Creates an A record `frontend.test-public.trave.lol → <LB IP>` in Cloud DNS
4. If the Ingress is deleted, the DNS record is cleaned up (`policy: sync`)

**Why:** No manual DNS management. Deploy a service → DNS just works.

---

## 16. How database credentials are accessed using External Secrets

**Answer:**
1. Terraform creates secrets in GCP Secret Manager: `voyager-prod-db-password`, `voyager-prod-db-username`, `voyager-prod-jwt-key`
2. A `ClusterSecretStore` named `gcp-secret-manager` connects to the correct GCP project using Workload Identity
3. The backend Helm chart includes an `ExternalSecret` template that references these remote secrets
4. External Secrets operator pulls the values and creates a Kubernetes Secret named `voyager-backend`
5. The backend Deployment mounts the secret via `envFrom.secretRef`

**Verify:** `kubectl get externalsecrets -n sample-app` shows the sync status.

---

## 17. Student can demonstrate automatic DNS record creation

**Answer:** To demo:
1. Edit frontend Ingress to add a host: `dnstest.prod-public.trave.lol`
2. External DNS logs will show it creating the record
3. Check Cloud DNS: `gcloud dns record-sets list --zone=prod-public --project=voyager-prod-487719 | grep dnstest`
4. `dig dnstest.prod-public.trave.lol` returns the LB IP

---

## 18. Rollback capability

**Answer:** Multiple rollback methods:
1. **ArgoCD UI/CLI**: `argocd app history <app>` shows revisions. `argocd app rollback <app> <revision>` restores previous state
2. **Git revert**: Revert the image tag commit in Git → ArgoCD auto-syncs to the old version
3. **Manual tag update**: Change the image tag in `values-prod.yaml` back to a previous SHA → commit → ArgoCD deploys the old image

The CI pipeline commits image SHAs (not `latest`), so every deployment is traceable and reversible.

---

## 19. Why sample-app namespace is used

**Answer:** Isolating the application in its own namespace:
- Prevents resource name conflicts with monitoring/tools
- Allows namespace-scoped RBAC policies
- Makes it easy to see all app resources: `kubectl get all -n sample-app`
- Clean separation of concerns

---

## 20. CI/CD pipeline stages

**Answer:**
1. **test** — `go build`, `go vet` on backend code
2. **build** — Build Docker images for backend and frontend, push to Artifact Registry
3. **deploy-test** — Update image tag in `values-test.yaml`, commit to Git. ArgoCD auto-syncs to test cluster
4. **approval** — Manual gate (human must click "approve" in GitLab)
5. **deploy-prod** — Update image tag in `values-prod.yaml`, commit to Git. ArgoCD auto-syncs to prod cluster

Pipeline only runs on `main` branch. Test stage runs on any branch with backend changes.
