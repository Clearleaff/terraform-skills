mock_provider "google" {}

variables {
  project_id           = "example-sandbox-123"
  github_owner_id      = "1111"
  github_repository_id = "2222"
}

run "all_eight_scenarios" {
  command = plan

  assert {
    condition     = google_storage_bucket.eval_tfstate.uniform_bucket_level_access && google_storage_bucket.eval_tfstate.public_access_prevention == "enforced"
    error_message = "Scenario 1: State bucket must enforce uniform access and public access prevention."
  }

  assert {
    condition     = google_compute_router_nat.eval_nat.nat_ip_allocate_option == "MANUAL_ONLY" && length(google_compute_router_nat.eval_nat.nat_ips) == 1
    error_message = "Scenario 2: NAT must use MANUAL_ONLY with one static IP."
  }

  assert {
    condition     = strcontains(google_iam_workload_identity_pool_provider.eval_github.attribute_condition, "refs/heads/main")
    error_message = "Scenario 3: WIF must restrict to main branch."
  }

  assert {
    condition     = google_compute_subnetwork.eval_app.ip_cidr_range != google_compute_subnetwork.eval_app_v2.ip_cidr_range
    error_message = "Scenario 4: Parallel migration VPC must use non-overlapping CIDRs."
  }

  assert {
    condition     = google_storage_bucket.eval_data.public_access_prevention == "enforced"
    error_message = "Scenario 5: Data bucket must enforce public access prevention."
  }

  assert {
    condition     = google_compute_instance.eval_vm.shielded_instance_config[0].enable_secure_boot && length(google_compute_instance.eval_vm.network_interface[0].access_config) == 0
    error_message = "Scenario 6: VM must be shielded with no public IP."
  }

  assert {
    condition     = google_compute_ssl_policy.eval_tls.min_tls_version == "TLS_1_2"
    error_message = "Scenario 7: SSL policy must enforce TLS 1.2+."
  }

  assert {
    condition     = length(google_project_iam_audit_config.eval_audit.audit_log_config) == 3
    error_message = "Scenario 8: Audit config must enable ADMIN_READ, DATA_READ, and DATA_WRITE."
  }
}
