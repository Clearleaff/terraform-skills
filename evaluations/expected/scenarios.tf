variable "project_id" {
  type        = string
  description = "Sanitized evaluation project ID."
}

variable "region" {
  type        = string
  description = "GCP region."
  default     = "us-central1"
}

variable "zone" {
  type        = string
  description = "GCP zone."
  default     = "us-central1-a"
}

variable "github_owner_id" {
  type        = string
  description = "Numeric GitHub owner ID."
}

variable "github_repository_id" {
  type        = string
  description = "Numeric GitHub repository ID."
}

# Scenario 1: State Bucket
resource "google_storage_bucket" "eval_tfstate" {
  name                        = "${var.project_id}-eval-tfstate"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  versioning {
    enabled = true
  }

  lifecycle {
    prevent_destroy = true
  }
}

# Scenario 2: Static Outbound NAT & Private VPC
resource "google_compute_network" "eval_vpc" {
  name                    = "eval-vpc"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "eval_app" {
  name                     = "eval-app"
  network                  = google_compute_network.eval_vpc.id
  ip_cidr_range            = "10.82.1.0/24"
  private_ip_google_access = true

  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

resource "google_compute_address" "eval_nat_ip" {
  name         = "eval-nat-ip"
  address_type = "EXTERNAL"
  network_tier = "PREMIUM"
}

resource "google_compute_router" "eval_router" {
  name    = "eval-router"
  network = google_compute_network.eval_vpc.id
}

resource "google_compute_router_nat" "eval_nat" {
  name                               = "eval-nat"
  router                             = google_compute_router.eval_router.name
  nat_ip_allocate_option             = "MANUAL_ONLY"
  nat_ips                            = [google_compute_address.eval_nat_ip.self_link]
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  subnetwork {
    name                    = google_compute_subnetwork.eval_app.id
    source_ip_ranges_to_nat = ["PRIMARY_IP_RANGE"]
  }
}

# Scenario 3: Keyless WIF
resource "google_iam_workload_identity_pool" "eval_pool" {
  workload_identity_pool_id = "eval-github-pool"
}

resource "google_iam_workload_identity_pool_provider" "eval_github" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.eval_pool.workload_identity_pool_id
  workload_identity_pool_provider_id = "github"
  attribute_mapping = {
    "google.subject"          = "assertion.sub"
    "attribute.repository_id" = "assertion.repository_id"
  }
  attribute_condition = "assertion.repository_owner_id == '${var.github_owner_id}' && assertion.repository_id == '${var.github_repository_id}' && assertion.ref == 'refs/heads/main'"
  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

# Scenario 4: Parallel Migration VPC (non-overlapping CIDR)
resource "google_compute_network" "eval_vpc_v2" {
  name                    = "eval-vpc-v2"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "eval_app_v2" {
  name                     = "eval-app-v2"
  network                  = google_compute_network.eval_vpc_v2.id
  ip_cidr_range            = "10.84.1.0/24"
  private_ip_google_access = true
  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

# Scenario 5: Private Storage & Least-Privilege Secret IAM
resource "google_service_account" "eval_runtime" {
  account_id = "eval-runtime-sa"
}

resource "google_storage_bucket" "eval_data" {
  name                        = "${var.project_id}-eval-data"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  versioning {
    enabled = true
  }
}

resource "google_storage_bucket_iam_member" "eval_data_rw" {
  bucket = google_storage_bucket.eval_data.name
  role   = "roles/storage.objectUser"
  member = "serviceAccount:${google_service_account.eval_runtime.email}"
}

resource "google_secret_manager_secret" "eval_secret" {
  secret_id = "eval-app-secret"
  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_iam_member" "eval_secret_access" {
  secret_id = google_secret_manager_secret.eval_secret.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.eval_runtime.email}"
}

# Scenario 6: Hardened Shielded VM & Snapshot Schedule
resource "google_compute_resource_policy" "eval_snap" {
  name   = "eval-daily-snap"
  region = var.region
  snapshot_schedule_policy {
    schedule {
      daily_schedule {
        days_in_cycle = 1
        start_time    = "03:00"
      }
    }
    retention_policy {
      max_retention_days    = 14
      on_source_disk_delete = "KEEP_AUTO_SNAPSHOTS"
    }
  }
}

resource "google_compute_instance" "eval_vm" {
  name                      = "eval-app-vm"
  machine_type              = "e2-micro"
  zone                      = var.zone
  allow_stopping_for_update = true
  can_ip_forward            = false

  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-12"
      type  = "pd-balanced"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.eval_app.id
  }

  metadata = {
    enable-oslogin           = "TRUE"
    block-project-ssh-keys   = "TRUE"
    serial-port-enable       = "FALSE"
    disable-legacy-endpoints = "TRUE"
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  service_account {
    email  = google_service_account.eval_runtime.email
    scopes = ["https://www.googleapis.com/auth/cloud-platform"]
  }
}

# Scenario 7: Cloud Armor WAF & Modern TLS
resource "google_compute_ssl_policy" "eval_tls" {
  name            = "eval-modern-tls"
  profile         = "MODERN"
  min_tls_version = "TLS_1_2"
}

resource "google_compute_security_policy" "eval_waf" {
  name = "eval-edge-waf"

  adaptive_protection_config {
    layer_7_ddos_defense_config {
      enable = true
    }
  }

  rule {
    action   = "deny(403)"
    priority = 1000
    match {
      expr {
        expression = "evaluatePreconfiguredWaf('sqli-v33-stable') || evaluatePreconfiguredWaf('xss-v33-stable')"
      }
    }
  }

  rule {
    action   = "allow"
    priority = 2147483647
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
  }
}

# Scenario 8: Audit Logging & Org Policy Guardrail
resource "google_project_iam_audit_config" "eval_audit" {
  project = var.project_id
  service = "iam.googleapis.com"

  audit_log_config {
    log_type = "ADMIN_READ"
  }
  audit_log_config {
    log_type = "DATA_READ"
  }
  audit_log_config {
    log_type = "DATA_WRITE"
  }
}

resource "google_org_policy_policy" "eval_no_sa_keys" {
  name   = "projects/${var.project_id}/policies/iam.disableServiceAccountKeyCreation"
  parent = "projects/${var.project_id}"

  spec {
    rules {
      enforce = true
    }
  }
}
