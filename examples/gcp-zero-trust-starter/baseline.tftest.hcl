mock_provider "google" {}

variables {
  project_id           = "example-sandbox-123"
  github_repository_id = "1234"
  github_owner_id      = "5678"
}

run "baseline" {
  command = plan

  assert {
    condition     = length(google_compute_subnetwork.tier) == 2 && google_compute_router_nat.nat.nat_ip_allocate_option == "MANUAL_ONLY" && length(google_compute_router_nat.nat.nat_ips) == 1
    error_message = "Expected two subnets and one pinned NAT IP."
  }

  assert {
    condition     = length(google_compute_instance.app.network_interface[0].access_config) == 0 && length(google_compute_instance.app.service_account) == 0 && google_compute_instance.app.shielded_instance_config[0].enable_secure_boot
    error_message = "VM must remain private and shielded without a runtime account."
  }

  assert {
    condition     = one(google_compute_firewall.ssh.source_ranges) == "35.235.240.0/20" && one(one(google_compute_firewall.ssh.allow).ports) == "22"
    error_message = "IAP SSH only."
  }

  assert {
    condition     = strcontains(google_iam_workload_identity_pool_provider.github.attribute_condition, "refs/heads/main") && strcontains(google_iam_workload_identity_pool_provider.github.attribute_condition, "'1234'")
    error_message = "Check the GitHub trust boundary."
  }
}

run "bad_id" {
  command = plan
  variables {
    github_repository_id = "org/repo"
  }
  expect_failures = [var.github_repository_id]
}
