# Service Account for GKE nodes
resource "google_service_account" "gke_nodes" {
    account_id   = "gke-nodes-prod"
    display_name = "GKE Nodes prod"
    project      = var.project_id
}

# GKE Cluster - prod
module "gke" {
    source = "terraform-google-modules/kubernetes-engine/google//modules/private-cluster"
    version = "~> 33.0"

    service_account = google_service_account.gke_nodes.email

    project_id = var.project_id
    name = "voyager-prod"
    region = var.region
    zones = var.gke_zones

    network             = module.vpc.network_name
    subnetwork          = module.vpc.subnets_names[0]
    ip_range_pods       = "pods"
    ip_range_services   = "services"

    # Private cluster settings
    enable_private_nodes    = true
    enable_private_endpoint = false     # Allow kubectl from outside
    master_ipv4_cidr_block  = "172.16.0.0/28"

    # Master authorized networks
    master_authorized_networks = [
        {
            cidr_block      = "85.253.158.197/32"
            display_name    = "Admin"
        }
    ]

    # Node pods
    remove_default_node_pool = true

    node_pools = [
        {
            name                = "main"
            machine_type        = "e2-medium"   # 2 vCPU, 4GB
            min_count           = 1
            max_count           = 3
            initial_node_count  = 1
            disk_size_gb        = 30
            disk_type           = "pd-standard"
            spot                = var.use_spot_nodes
            auto_repair         = true
            auto_upgrade        = true
        },
        {
            name                = "monitoring"
            machine_type        = "e2-medium"   # 2 vCPU, 4GB
            min_count           = 0
            max_count           = 2
            initial_node_count  = 0
            disk_size_gb        = 30
            disk_type           = "pd-standard"
            spot                = var.use_spot_nodes
            auto_repair         = true
            auto_upgrade        = true
        },
        {
            name                = "tools"
            machine_type        = "e2-small"   # 2 vCPU, 2GB
            min_count           = 1
            max_count           = 2
            initial_node_count  = 1
            disk_size_gb        = 20
            disk_type           = "pd-standard"
            spot                = var.use_spot_nodes
            auto_repair         = true
            auto_upgrade        = true
        },
    ]

    node_pools_labels = {
        main        = { "pool" = "main" }
        monitoring  = { "pool" = "monitoring" }
        tools       = { "pool" = "tools" }
    }

    node_pools_taints = {
        monitoring = [
            {
                key     = "dedicated"
                value   = "monitoring"
                effect  = "NO_SCHEDULE"
            }
        ]
        tools = [
            {
                key     = "dedicated"
                value   = "tools"
                effect  = "NO_SCHEDULE"                
            }
        ]
    }

}

# Grant min permissions to node SA
resource "google_project_iam_member" "gke_node_roles" {
    for_each = toset([
        "roles/logging.logWriter",
        "roles/monitoring.metricWriter",
        "roles/monitoring.viewer",
        "roles/stackdriver.resourceMetadata.writer",
        "roles/artifactregistry.reader", 
    ])

    project = var.project_id
    role = each.value
    member = "serviceAccount:${google_service_account.gke_nodes.email}"
}