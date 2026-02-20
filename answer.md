# Review Questions & Answers

## Mandatory

### 1. A README file with project overview, setup instructions, and usage guide exists
Yes. See `README.md` in the project root. It has the architecture diagram, GCP project info, repo structure, setup instructions (terraform commands, kubectl credentials, DNS setup at Namecheap), CI/CD pipeline description, how to access every service (public URLs + port-forward commands), monitoring dashboards, rollback procedures, and cost optimization table.

### 2. A GitLab repository with all source code and configuration files exists
Yes. The repo is hosted on Gitea at `https://gitea.kood.tech/mohamedsakr/voyager.git`. It contains all terraform, argocd, helm charts, sample-app source code, CI/CD pipeline, and documentation. Gitea repo is Mirrored at gitlab repo `https://gitlab.com/sakr970/voyager-gitlab`  

### 3. A GitLab repository is well structured to separate different components
Yes. Each component has its own directory:
- `terraform/shared/`, `terraform/test/`, `terraform/prod/` — infrastructure
- `argocd/test/`, `argocd/prod/` — ArgoCD application manifests
- `sample-app-main/backend/`, `sample-app-main/frontend/` — app source + helm charts
- `.gitlab-ci.yml` — CI/CD pipeline

### 4. Architecture diagram exists and clearly communicates key components and relationships
Yes. The README.md contains an ASCII architecture diagram showing the flow from Git → GitLab CI → Artifact Registry → Test/Prod clusters with their node pools, and down to Cloud SQL.

### 5. Student can explain reasoning behind choosing the specific cloud provider
We chose Google Cloud Platform because:
- $300 free credits for 90 days covers the whole project
- One free zonal GKE control plane — used for test, saves ~$73/month
- Simple project-based IAM — each environment is a separate GCP project
- Native Workload Identity — pods authenticate to GCP services without managing keys
- Good official Terraform modules for VPC, GKE, NAT
- Tight integration between GKE, Cloud SQL, Secret Manager, Cloud DNS, Artifact Registry

### 6. Student can explain the cost optimization strategies used for cloud resources
- **Instance size optimization**: Test uses `db-f1-micro` (~$7/mo), prod uses `db-custom-1-3840` (smallest HA-capable). Test nodes are `e2-medium`/`e2-small`, prod similar but on-demand.
- **Billing alerts**: Set up at 25%, 50%, 75% thresholds in GCP Console.
- **Lifecycle policies**: Artifact Registry keeps only last 10 tagged images, deletes untagged after 7 days. GCS log bucket auto-deletes after 7 days.
- **Test environment is cheap**: Zonal cluster (free control plane), spot nodes (~60-80% cheaper), no HA database, backups disabled.
- **Monitoring pool min_count=0** in prod: Autoscaler can scale it down to zero when idle.
- **Resource cleanup**: `terraform destroy` can tear down everything. Small disk sizes (20-30GB nodes, 10GB DB).

### 7. Student can explain what is least privilege principle and why it is important
Least privilege means giving each user or service account only the minimum permissions it needs to do its job, nothing more. It's important because:
- If a service account gets compromised, the attacker can only do limited damage
- Prevents accidental changes to resources outside your scope
- Makes auditing easier — you know exactly who can do what

In our project: GKE node SA only has `logging.logWriter`, `monitoring.metricWriter`, `monitoring.viewer`, `stackdriver.resourceMetadata.writer`, and `artifactregistry.reader`. External Secrets SA only has `secretmanager.secretAccessor`. External DNS SA only has `dns.admin`. Loki SA only has `storage.objectUser` on its specific bucket.

### 8. Separate user for administrative tasks exists
Yes. Day-to-day work uses the `terraform-admin@voyager-shared-487719.iam.gserviceaccount.com` service account. The root/owner account is not used for regular tasks.

### 9. Student can explain why separate user is needed for administrative tasks and why root user must not be used
The root/owner account has unlimited access to everything — billing, IAM, all resources. If you use it daily, you risk accidentally deleting critical resources or having credentials stolen. A separate admin account with scoped permissions limits the blast radius. If that account gets compromised, the attacker can't change billing or IAM policies.

### 10. MFA is enabled for all users
Yes. MFA (multi-factor authentication) is enabled on the Google account used for the project.

### 11. Separate accounts/projects exist for testing and production environments, as well as shared resources
Yes. Three GCP projects:
- `voyager-shared-487719` — Artifact Registry, Terraform state bucket
- `voyager-test-487719` — test VPC, GKE, Cloud SQL, DNS
- `voyager-prod-487719` — prod VPC, GKE, Cloud SQL, DNS

### 12. Student can explain benefits and drawbacks of using separate accounts/projects
**Benefits:**
- Blast radius isolation — a misconfiguration in test can't affect prod
- Separate billing — easy to see cost per environment
- Separate IAM — test devs don't need prod access
- Easier cleanup — `terraform destroy` one project without touching others

**Drawbacks:**
- More overhead to manage (3 projects instead of 1)
- Cross-project IAM can be tricky (e.g., allowing prod GKE to pull from shared Artifact Registry)
- Terraform state is per-project, requires coordination

### 13. Billing alerts exist
Yes. Configured at 25%, 50%, 75% thresholds in the GCP Console for each project.

### 14. Infrastructure is provisioned using Terraform
Yes. Everything is in `terraform/shared/`, `terraform/test/`, `terraform/prod/`. This includes VPC, subnets, NAT, firewall rules, GKE cluster, Cloud SQL, DNS zones, TLS certificates, Secret Manager secrets, GCS buckets, IAM bindings, and ArgoCD Helm install.

### 15. Terraform state is stored in a storage bucket
Yes. All three terraform configs use `backend "gcs"` with bucket `voyager-terraform-state-487719` and different prefixes (`shared`, `test`, `prod`).

### 16. Terraform is not used to install Helm charts, except for ArgoCD
Correct. Only ArgoCD is installed via the Terraform Helm provider (in `terraform/test/helm.tf` and `terraform/prod/helm.tf`). All other tools (External Secrets, External DNS, Prometheus, Grafana, Loki, Promtail, Postgres Exporter, sample-app) are installed through ArgoCD Application manifests.

### 17. Student has registered a domain name for the project
Yes. `trave.lol` registered at Namecheap.

### 18. Private container/artifact registry exists in the shared account
Yes. `europe-west1-docker.pkg.dev/voyager-shared-487719/voyager/` — a private Docker Artifact Registry in the shared project. Also a Helm OCI registry `voyager-helm`.

### 19. Private container/artifact registry contains images of frontend and backend applications
Yes. The CI/CD pipeline builds and pushes both `backend` and `frontend` images to the registry, tagged with the git commit SHA and `latest`.

### 20. Virtual Private Cloud (VPC) exists
Yes. Each environment has its own VPC:
- `voyager-test-vpc` in `voyager-test-487719`
- `voyager-prod-vpc` in `voyager-prod-487719`

### 21. VPC and subnets are configured within the appropriate IPv4 address ranges
Yes. Both VPCs use:
- Node subnet: `10.0.0.0/20` (within 10.0.0.0/8 private range)
- Pod range: `10.4.0.0/14`
- Service range: `10.8.0.0/20`
All within the `10.0.0.0/8` private address space.

### 22. Firewall rules/security groups exist and are properly configured
Yes. Two firewall rules per VPC:
- `allow-internal`: Allows all TCP/UDP/ICMP from `10.0.0.0/8` (internal only)
- `allow-health-checks`: Allows TCP from Google health check ranges (`130.211.0.0/22`, `35.191.0.0/16`)

### 23. NAT gateway exists
Yes. Cloud NAT is configured via the `terraform-google-modules/cloud-nat` module in both test and prod VPCs. It covers all subnets and all IP ranges.

### 24. Student can explain why NAT gateway is needed and how it works
Our GKE nodes are private — they have no public IP addresses. But they still need to reach the internet to pull container images, download Helm charts, etc. The NAT gateway sits at the VPC edge and translates private IPs to a public IP for outbound traffic. It allows outbound internet access without exposing the nodes publicly. Inbound traffic from the internet still goes through the load balancers, not through NAT.

### 25. Internal and external load balancers exist
Yes.
- **External LBs**: Created automatically by GKE for the frontend and backend Ingress resources. These have public IPs (e.g., `34.102.192.106` for test frontend, `136.110.128.245` for prod backend).
- **Internal LBs**: ArgoCD and Grafana use `service.type: LoadBalancer` with annotation `networking.gke.io/load-balancer-type: Internal`. Their IPs are private (e.g., `10.0.0.6` for test ArgoCD, `10.0.0.18` for prod ArgoCD).

### 26. Student can explain the difference between internal and external load balancers
- **External LB**: Has a public IP reachable from the internet. Used for services that need to be publicly accessible (frontend, backend API).
- **Internal LB**: Has a private IP only accessible from within the VPC (or via VPN/port-forward). Used for internal tools like ArgoCD and Grafana that shouldn't be exposed to the internet.
- You use external when users/clients need access, and internal when only developers/operators need access for security.

### 27. Kubernetes cluster with three node groups/pools exists
Yes. Both test and prod clusters have three pools:
- `main` — for the sample app (backend + frontend)
- `monitoring` — for Prometheus, Grafana, Loki, Promtail, Postgres Exporter
- `tools` — for ArgoCD, External Secrets, External DNS

### 28. Application pods are deployed to the correct node group/pool
Yes. Verified with `kubectl get pods -A -o wide`:
- `sample-app` namespace (backend, frontend) → nodes with `pool=main`
- `monitoring` namespace (Prometheus, Grafana, Loki, etc.) → nodes with `pool=monitoring`
- `argocd`, `external-secrets`, `external-dns` namespaces → nodes with `pool=tools`

This is enforced with `nodeSelector` and `tolerations` in all Helm values.

### 29. Applications are logically organized into namespaces, sample-app pods in sample-app namespace
Yes. Namespaces used:
- `sample-app` — backend and frontend
- `argocd` — ArgoCD
- `monitoring` — Prometheus, Grafana, Loki, Promtail, Postgres Exporter
- `external-secrets` — External Secrets operator
- `external-dns` — External DNS
- `default` — kept empty

### 30. Production cluster control plane is Highly Available (HA) and node groups are split across multiple availability zones
Yes. The prod cluster is regional (deployed across `europe-west1-b`, `europe-west1-c`, `europe-west1-d`), which means the control plane has replicas in all three zones. Node pools are also spread across these zones.

### 31. Student can explain High Availability (HA), its benefits and drawbacks
HA means your system keeps running even if one component fails. In our case, if one zone goes down, the other two zones still serve traffic.

**Benefits:** No single point of failure, better uptime, automatic failover.
**Drawbacks:** Costs more (3x control plane replicas, nodes in 3 zones instead of 1), more complexity (need to handle cross-zone networking), higher data transfer costs between zones.

### 32. Kubernetes cluster is created using standard mode (not Autopilot)
Yes. Both clusters use the `private-cluster` module from `terraform-google-modules/kubernetes-engine`, which creates Standard mode GKE clusters. Autopilot is not used.

### 33. Kubernetes cluster's control plane and nodes do not have public IP addresses
Yes. `enable_private_nodes = true` and the control plane has a private endpoint at `172.16.0.0/28`. We set `enable_private_endpoint = false` so we can still reach the API from authorized networks (our admin IP) for `kubectl`, but control plane nodes themselves don't have public IPs.

### 34. Student can explain benefits and drawbacks of not using public IP addresses
**Benefits:**
- Reduces attack surface — nodes can't be reached from the internet
- No need to secure SSH or API on public IPs
- Forces all traffic through proper channels (LB, NAT)

**Drawbacks:**
- Need NAT for outbound internet (extra cost)
- Need authorized networks or VPN to use kubectl
- Debugging is harder — can't SSH directly to nodes from outside

### 35. Private and public DNS zones exist
Yes. For each environment:
- **Public zone**: `test-public.trave.lol` / `prod-public.trave.lol` — resolves from anywhere on the internet
- **Private zone**: `test-private.trave.lol` / `prod-private.trave.lol` — resolves only from within the VPC

### 36. Student can explain benefits and drawbacks of using private and public DNS zones
**Public zones** let external users reach your services (frontend, API). Anyone can resolve these names.

**Private zones** keep internal service names hidden from the internet. For example, `db.test-private.trave.lol` resolves to the Cloud SQL private IP — but only from inside the VPC. Someone on the internet can't even see that name exists.

**Benefits of private zones:** Security (attackers can't discover internal endpoints), clean separation of internal vs external services.
**Drawbacks:** Need VPN or being inside the VPC to resolve them, adds complexity.

### 37. TLS certificates for private and public DNS zones exist
Yes. Google-managed wildcard certificates are created via Certificate Manager:
- `*.test-public.trave.lol` + `test-public.trave.lol`
- `*.prod-public.trave.lol` + `prod-public.trave.lol`

These are configured with DNS authorization and certificate maps in Terraform.

### 38. Student can explain what are TLS certificates and why they are used
TLS certificates encrypt traffic between the user's browser and your server (HTTPS). They also prove that the server is who it claims to be — so users know they're talking to the real site, not an impostor. Without TLS, anyone on the network could read or modify the traffic (like passwords, session tokens).

### 39. Storage bucket for logs exists
Yes. Two GCS buckets:
- `voyager-test-logs-487719` (test)
- `voyager-prod-logs-487719` (prod)

Both have versioning enabled, 7-day lifecycle delete policy, 7-day soft delete retention, and uniform bucket-level access. Loki uses these to store log chunks and index data.

### 40. Managed Postgres database exists
Yes. Cloud SQL PostgreSQL 16 instances:
- `voyager-test-db` — `db-f1-micro`, zonal, private IP only
- `voyager-prod-db` — `db-custom-1-3840`, regional (HA), private IP only

### 41. Production database is Highly Available (HA)
Yes. `voyager-prod-db` has `availability_type = "REGIONAL"` which means Cloud SQL maintains a standby replica in a different zone. If the primary fails, automatic failover happens with minimal downtime.

### 42. Point in time recovery and daily backups exist for production database
Yes. Prod database has:
- `point_in_time_recovery_enabled = true`
- `transaction_log_retention_days = 7`
- `retained_backups = 30` daily backups
- Backup starts at 03:00 UTC

### 43. Student can explain the difference between point in time recovery and daily backups
**Daily backups** are full snapshots taken once per day. If something breaks at 3pm, you can only restore to the last backup at 3am — you lose 12 hours of data.

**Point in time recovery (PITR)** uses transaction logs (WAL) that record every single change. You can restore to ANY second, not just backup time. So if something breaks at 3pm, you can restore to 2:59pm and lose almost nothing.

PITR costs more (log storage) and needs continuous log shipping, but it gives much better recovery granularity.

### 44. ArgoCD is installed and operational in the Kubernetes cluster
Yes. ArgoCD is running on both clusters, installed via Terraform Helm provider. Access via:
```
kubectl port-forward svc/argocd-server -n argocd 8080:80
```
User: `admin`, password: get from `kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d`

### 45. App of apps pattern is used in ArgoCD
Yes. There's a parent Application called `voyager-test-apps` (test) / `voyager-prod-apps` (prod) that points to the `argocd/test/applications/` or `argocd/prod/applications/` Helm chart directory. This chart contains templates for all child applications (backend, frontend, external-dns, external-secrets, prometheus, grafana, loki, promtail, postgres-exporter, gcp-secret-store, monitoring-secrets). When the parent syncs, it creates all child Applications, and each child syncs independently.

### 46. Student can explain why ArgoCD is used and how it works
ArgoCD is a GitOps tool. Instead of running `helm install` manually, you define the desired state in Git (ArgoCD Application manifests). ArgoCD watches the Git repo, compares what's in Git with what's actually running in the cluster, and automatically applies any differences. This means:
- Git is the single source of truth
- Deployments are auditable (every change is a git commit)
- Automatic self-healing — if someone manually changes something in the cluster, ArgoCD reverts it
- Easy rollback — just revert a git commit

### 47. External Secrets is installed with Helm chart and ArgoCD
Yes. Installed via ArgoCD Application (`argocd/test/applications/templates/external-secrets.yaml`). Runs in the `external-secrets` namespace on the `tools` node pool.

### 48. Student can explain why External Secrets is used and how it works
External Secrets connects Kubernetes secrets to cloud secret managers. Instead of storing passwords in Git or in Kubernetes manually, you:
1. Store the secret in Google Secret Manager (created by Terraform)
2. Create an `ExternalSecret` resource in Kubernetes that references the Secret Manager key
3. The External Secrets operator reads the value from Secret Manager and creates a Kubernetes Secret

This way, secrets never appear in Git. The operator uses Workload Identity (GKE SA → GCP SA with `secretmanager.secretAccessor` role) to authenticate, so no keys are stored anywhere.

### 49. Git repository does not contain any sensitive data
Correct. No API keys, passwords, or credentials in the repo. Database passwords are in Secret Manager. The only things that look sensitive are the Discord webhook URL (not critical) and the Grafana placeholder password `CHANGE_ME_use_external_secret` (which is just a default).

### 50. Database credentials are stored in cloud provider secret management service and accessed using External Secrets
Yes. In Secret Manager:
- `voyager-test-db-password`, `voyager-test-db-username`, `voyager-test-jwt-key` (test project)
- `voyager-prod-db-password`, `voyager-prod-db-username`, `voyager-prod-jwt-key` (prod project)

The backend Helm chart includes an `ExternalSecret` template that pulls these into a Kubernetes Secret. The ClusterSecretStore (`gcp-secret-manager`) uses Workload Identity to authenticate with GCP.

### 51. External DNS is installed with Helm chart and ArgoCD
Yes. Installed via ArgoCD Application, runs in `external-dns` namespace on `tools` node pool. Uses Workload Identity to manage Cloud DNS records.

### 52. Student can explain why External DNS is used and what it does
External DNS watches Kubernetes Ingress/Service resources and automatically creates DNS records in Cloud DNS. Without it, every time you deploy a new service with an Ingress, you'd have to manually go to Cloud DNS and create an A record. With External DNS, you just set the `host` field in the Ingress, and the DNS record appears automatically within a minute.

### 53. Student can demonstrate automatic DNS record creation
To demo: edit the frontend Ingress to add another host (e.g., `dnstest.prod-public.trave.lol`) `sample-app-main/frontend/helm/values-prod.yaml`
```bash
ingress:
  hosts:
    - host: frontend.prod-public.trave.lol
      paths:
        - path: /
          pathType: Prefix
    - host: dnstest.prod-public.trave.lol
      paths:
        - path: /
          pathType: Prefix
```
then check Cloud DNS — the A record should appear automatically:
```bash
kubectl edit ingress voyager-frontend -n sample-app  # add dnstest.prod-public.trave.lol
# Wait ~60 seconds
gcloud dns record-sets list --zone=prod-public --project=voyager-prod-487719 | grep dnstest
```

### 54. Prometheus is installed with Helm chart and ArgoCD
Yes. `kube-prometheus-stack` chart installed via ArgoCD Application. Runs on `monitoring` node pool. Includes Prometheus, Alertmanager, and kube-state-metrics.

### 55. Prometheus Postgres exporter is installed with Helm chart and ArgoCD
Yes. Installed via ArgoCD Application (`postgres-exporter.yaml`). Connects to Cloud SQL at `db.{env}-private.trave.lol` using credentials from External Secrets.

### 56. Prometheus alerts are configured
Yes. Alertmanager is configured with Discord notifications:
- Route: all alerts go to the `discord` receiver
- Discord webhook sends alerts with alert name and summary
- Built-in kube-prometheus-stack rules fire for things like high CPU, pod crashes, node pressure, etc.

To trigger a test alert: scale down a deployment to cause `KubePodNotReady` to fire, then check Discord.

### 57. Loki is installed with Helm chart and ArgoCD
Yes. Loki runs on the `monitoring` node pool. It uses GCS (`voyager-{env}-logs-487719`) as backend storage via Workload Identity.

### 58. Grafana is installed with Helm chart and ArgoCD
Yes. Grafana runs on `monitoring` node pool with internal LoadBalancer. Access via:
```
kubectl port-forward svc/grafana -n monitoring 3000:80
```
User: `admin`, password: `CHANGE_ME_use_external_secret`

### 59. Prometheus and Loki are configured as data sources in Grafana
Yes. Configured in the Grafana Helm values (automatically provisioned):
- Prometheus: `http://kube-prometheus-stack-prometheus.monitoring.svc:9090`
- Loki: `http://loki.monitoring.svc:3100`
- Google Cloud Monitoring: `stackdriver` type with GCE auth

### 60. Dashboard displaying general kubernetes cluster metrics exists
Yes. Grafana dashboards auto-imported from Grafana.com:
- **Kubernetes Cluster** (gnetId: 6417) — shows cluster CPU/memory usage, node count, pod status
- **Kubernetes Pods** (gnetId: 6336) — per-pod CPU/memory/network metrics

### 61. Dashboard displaying Postgres database metrics exists
Yes. **PostgreSQL Database** dashboard (gnetId: 9628) — shows active connections, transactions per second, tuple operations (inserts/updates/deletes), cache hit ratio, database size, lock info.

### 62. Dashboard displaying logs from Sample application using Loki exists
Yes. **Loki Logs** dashboard (gnetId: 13639). You can filter by namespace `sample-app` to see backend logs. After register/login/logout actions in the frontend, the backend logs those API calls and they appear in the dashboard.

### 63. Sample application is installed with Helm chart and ArgoCD
Yes. Backend and frontend each have their own Helm chart in `sample-app-main/backend/helm/` and `sample-app-main/frontend/helm/`. They're deployed via ArgoCD Applications to the `sample-app` namespace.

### 64. Sample application Helm charts for prod and test environments are identical (reusable)
Yes. Same chart templates. Only the `values-test.yaml` and `values-prod.yaml` files differ (replica count, image tags, hostnames, DB credentials references).

### 65. All environment specific configuration is done in Helm values files
Yes. Differences between environments:
- `replicaCount`: 1 (test) vs 3 (prod)
- `ingress.hosts`: `*.test-public.trave.lol` vs `*.prod-public.trave.lol`
- `env.POSTGRES_SERVER_HOST`: `db.test-private.trave.lol` vs `db.prod-private.trave.lol`
- `externalSecrets.data`: references different Secret Manager keys per environment

### 66. Sample application production frontend is publicly accessible on the root domain
Yes. Prod frontend Ingress uses `host: frontend.prod-public.trave.lol`. External-DNS automatically creates the A record in the GCP Cloud DNS `prod-public` zone, pointing to the Ingress LB IP. Access via `http://frontend.prod-public.trave.lol`.

### 67. Sample application production frontend allows anyone to register, login and logout
Yes. The frontend shows a register/login page. You can create an account, log in, see your session, and log out. The backend handles auth with JWT tokens stored in a cookie.

### 68. GitLab CI pipeline exists
Yes. `.gitlab-ci.yml` with 5 stages: test → build → deploy-test → approval → deploy-prod.

### 69. Container image is built in GitLab CI and pushed to private registry in the shared account
Yes. The build stage creates Docker images for both backend and frontend, tagged with `$CI_COMMIT_SHORT_SHA` and `latest`, and pushes them to `europe-west1-docker.pkg.dev/voyager-shared-487719/voyager/`.

### 70. Manual approval is required before deployment to production
Yes. The `approve-prod` job has `when: manual` — someone must click "Play" in GitLab to approve. The `deploy-prod` stage depends on this approval.

### 71. Pipeline provides correct feedback about the deployment status
The pipeline commits updated image tags to Git, and ArgoCD auto-syncs. Because ArgoCD's LB is internal-only and GitLab.com runners are external, the pipeline can't directly call ArgoCD CLI to verify sync status. If the git push or image build fails, the pipeline fails immediately. For ArgoCD sync failures, you'd check ArgoCD UI.

### 72. Code changes to master branch automatically trigger deployment pipeline
Yes. The build and deploy-test stages have `rules: - if: '$CI_COMMIT_BRANCH == "main"'`. Any push to main triggers the full pipeline automatically. Test deployment happens without manual intervention.

### 73. Rollback capability exists to restore the Sample application to previous versions
Yes. Two methods:
1. **ArgoCD UI/CLI rollback**: `argocd app rollback backend <revision>` — rolls back to a previous sync revision
2. **Git revert**: `git revert <commit>` and push — ArgoCD auto-syncs to the reverted state

---

## Extra

### E1. CI/CD is implemented using self-managed GitLab instance
Not implemented. Using GitLab.com (SaaS) and Gitea at kood.tech for Git hosting.

### E2. Increased security by making everything private except production frontend/backend
Partially implemented:
- All internal services (ArgoCD, Grafana, Prometheus) use internal load balancers — not reachable from the internet
- GKE nodes are private (no public IPs)
- Cloud SQL is private-only
- No VPN is set up (not implemented)
- Private DNS zones exist but there's no VPN to access them from outside

### E3. VPN is configured to access private resources
Not implemented. Currently using `kubectl port-forward` to reach internal services.

### E4. Private DNS zone is used for private resources
Yes, private DNS zones exist (`test-private.trave.lol`, `prod-private.trave.lol`). The database is accessible at `db.test-private.trave.lol` and `db.prod-private.trave.lol` from within the VPC. But without VPN, these can't be accessed from outside.

### E5. Level of automation with IaC and CI/CD tools
High. Three `terraform apply` commands set up everything from VPC to ArgoCD. ArgoCD then auto-deploys all other services. CI/CD pipeline auto-builds and deploys on push. The only manual steps are: creating GCP projects, setting up billing alerts, adding NS records at Namecheap, and the initial app-of-apps registration.

### E6. Consistency and clarity of documentation
Three documentation files:
- `README.md` — project overview, setup guide, access instructions
- `answer.md` — this file, all review questions answered

### E7. Resilience and fault-tolerance strategy
- Prod GKE: Regional cluster, 3 availability zones, HA control plane
- Prod Cloud SQL: Regional HA with automatic failover
- Prod backups: 30 daily backups + 7-day PITR
- ArgoCD self-heal: Automatically reverts manual changes
- Multiple replicas: 3 pods each for backend/frontend in prod
- Node auto-repair and auto-upgrade enabled
