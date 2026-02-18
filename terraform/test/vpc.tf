# Use Google VPC module for simplicity
module "vpc" {
    source = "terraform-google-modules/network/google"
    version = "~> 9.0"

    project_id   = var.project_id
    network_name = "voyager-test-vpc"
    routing_mode = "REGIONAL"

    subnets = [
        {
            subnet_name           = "gke-subnet"
            subnet_ip             = "10.0.0.0/20"   # 4,096 IPs for nodes
            subnet_region         = var.region
            subnet_private_access = true
        }
    ]

    secondary_ranges = {
        gke-subnet = [
            {
                range_name    = "pods"
                ip_cidr_range = "10.4.0.0/14"       # 262,144 IPs for pods
            },
            {
                range_name    = "services"
                ip_cidr_range = "10.8.0.0/20"       # 4,096 IPs for services
            },
        ]
    }
}

# NAT Gateway
module "cloud_nat" {
    source = "terraform-google-modules/cloud-nat/google"
    version = "~> 5.0"

    project_id      = var.project_id
    region          = var.region
    router          = "voyager-test-router"
    network         = module.vpc.network_id
    create_router   = true

    source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}

# Firewall rules
resource "google_compute_firewall" "allow_internal" {
    name    = "voyager-test-allow-internal"
    network = module.vpc.network_name
    project = var.project_id

    allow {
        protocol    = "tcp"
        ports       = ["0-65535"]
    }
    allow {
        protocol    = "udp"
        ports       = ["0-65535"]
    }
    allow {
        protocol    = "icmp"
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
        "130.211.0.0/22",       # Google health check ranges
        "35.191.0.0/16",
    ]
}