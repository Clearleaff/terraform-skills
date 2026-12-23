# Firewall & Cloud NAT HCL Patterns

## Static Cloud NAT (`MANUAL_ONLY`)

```hcl
resource "google_compute_address" "nat_ip" {
  name         = "${var.name_prefix}-nat-ip"
  project      = var.project_id
  region       = var.region
  address_type = "EXTERNAL"
  network_tier = "PREMIUM"
}

resource "google_compute_router" "router" {
  name    = "${var.name_prefix}-router"
  project = var.project_id
  region  = var.region
  network = google_compute_network.vpc.id
}

resource "google_compute_router_nat" "nat" {
  name                               = "${var.name_prefix}-nat"
  project                            = var.project_id
  region                             = var.region
  router                             = google_compute_router.router.name
  nat_ip_allocate_option             = "MANUAL_ONLY"
  nat_ips                            = [google_compute_address.nat_ip.self_link]
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  subnetwork {
    name                    = google_compute_subnetwork.private_app.id
    source_ip_ranges_to_nat = ["ALL_IP_RANGES"]
  }

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}
```

## IAP-Only SSH & Chunked Egress Allowlist

```hcl
resource "google_compute_firewall" "allow_iap_ssh" {
  name          = "${var.name_prefix}-allow-iap-ssh"
  project       = var.project_id
  network       = google_compute_network.vpc.name
  direction     = "INGRESS"
  priority      = 1000
  source_ranges = ["35.235.240.0/20"] # Cloud IAP TCP forwarding

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  target_tags = ["iap-ssh"]
}

locals {
  egress_cidr_chunks = chunklist(var.egress_allowed_cidrs, 250)
}

resource "google_compute_firewall" "allow_egress_chunks" {
  count              = length(local.egress_cidr_chunks)
  name               = "${var.name_prefix}-allow-egress-${count.index}"
  project            = var.project_id
  network            = google_compute_network.vpc.name
  direction          = "EGRESS"
  priority           = 1000 + count.index
  destination_ranges = local.egress_cidr_chunks[count.index]

  allow {
    protocol = "tcp"
    ports    = ["443"]
  }

  target_tags = ["private-app"]
}

resource "google_compute_firewall" "deny_all_egress" {
  name               = "${var.name_prefix}-deny-all-egress"
  project            = var.project_id
  network            = google_compute_network.vpc.name
  direction          = "EGRESS"
  priority           = 65534
  destination_ranges = ["0.0.0.0/0"]

  deny {
    protocol = "all"
  }

  target_tags = ["private-app"]
}
```
