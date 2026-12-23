output "provider_name" {
  description = "Full resource name of the GitHub OIDC Workload Identity Pool Provider."
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "plan_account" {
  description = "Email of the read-only plan service account."
  value       = google_service_account.plan.email
}

output "outbound_ip" {
  description = "Reserved static regional IPv4 address used by Cloud NAT."
  value       = google_compute_address.egress.address
}
