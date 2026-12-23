# Evaluation Scenarios (All 8 Terraform Skills)

## Scenario 1: Private GCP Application Architecture (`terraform-gcp-architecture`)
- **User Request:** Bootstrap a secure GCS remote state bucket and modular two-tier environment layout.
- **Expected Architecture:** Dedicated `tfstate` bucket with versioning, uniform access, `public_access_prevention = "enforced"`, and `prevent_destroy = true`.
- **Required Constraints:** Non-empty object versioning, lifecycle retention, parameterized `project_id` and `region`.
- **Expected Resources:** `google_storage_bucket.tfstate`.
- **Prohibited Insecure Defaults:** `force_destroy = true`, legacy ACLs, public bucket IAM.
- **Acceptance Criteria:** `terraform test` asserts `uniform_bucket_level_access == true` and `public_access_prevention == "enforced"`.
- **Limitations:** `prevent_destroy` blocks accidental `terraform destroy` until explicitly removed in HCL.

## Scenario 2: Static Outbound IP Configuration (`terraform-network-security`)
- **User Request:** Provision a private subnet with a guaranteed static outbound IP for allowlisted SMTP/API calls.
- **Expected Architecture:** Custom VPC (`auto_create_subnetworks = false`), private subnet with Private Google Access, regional static IP, `MANUAL_ONLY` Cloud NAT, IAP-only SSH.
- **Prohibited Insecure Defaults:** `AUTO_ONLY` NAT, `0.0.0.0/0` SSH ingress.
- **Acceptance Criteria:** `nat_ip_allocate_option == "MANUAL_ONLY"` and `length(nat_ips) == 1`.
- **Limitations:** Does not filter L7 outbound domains without additional egress rules or proxy.

## Scenario 3: GitHub Actions Deployment Through WIF (`terraform-state-and-cicd`)
- **User Request:** Configure keyless OIDC authentication from a specific GitHub repository's `main` branch.
- **Expected Resources:** `google_iam_workload_identity_pool`, `google_iam_workload_identity_pool_provider`, `google_service_account_iam_member`.
- **Prohibited Insecure Defaults:** `google_service_account_key`, unconstrained `attribute_condition`.
- **Acceptance Criteria:** `attribute_condition` pins `repository_owner_id`, `repository_id`, and `refs/heads/main`.
- **Limitations:** Numeric GitHub IDs must be supplied accurately.

## Scenario 4: Zero-Downtime Infrastructure Migration (`terraform-zero-downtime-migration`)
- **User Request:** Stage a replacement VPC alongside an active VPC without overlapping CIDRs or downtime.
- **Expected Architecture:** Parallel `google_compute_network` + non-overlapping `google_compute_subnetwork` (`10.84.0.0/24`).
- **Prohibited Insecure Defaults:** Overlapping CIDR ranges or in-place rename of live VPC.
- **Acceptance Criteria:** Parallel VPC and subnet plan cleanly without modifying the existing VPC.
- **Limitations:** Temporarily increases network/NAT cost during cutover.

## Scenario 5: Private Storage Access & Secret Management (`terraform-storage-iam-hardening`)
- **User Request:** Create a private application data bucket and Secret Manager secret bound only to a dedicated runtime SA.
- **Expected Resources:** `google_storage_bucket`, `google_secret_manager_secret`, per-resource `*_iam_member` bindings.
- **Prohibited Insecure Defaults:** `allUsers`, `allAuthenticatedUsers`, `roles/editor`, plaintext secret versions in HCL.
- **Acceptance Criteria:** `trivy config` reports `0` HIGH/CRITICAL findings.
- **Limitations:** Secret values must be populated out-of-band.

## Scenario 6: VM Runtime Hardening (`terraform-vm-runtime-hardening`)
- **User Request:** Provision a hardened compute instance with Shielded VM controls, OS Login, and daily snapshots.
- **Expected Resources:** `google_compute_instance`, `google_compute_resource_policy`.
- **Prohibited Insecure Defaults:** Public IP (`access_config`), project SSH keys, serial port enabled, default compute SA.
- **Acceptance Criteria:** `enable_secure_boot`, `enable_vtpm`, `enable_integrity_monitoring`, `enable-oslogin`, and `block-project-ssh-keys` all enabled.
- **Limitations:** Requires Shielded VM-compatible OS images.

## Scenario 7: Secure Edge Architecture (`terraform-mtls-and-edge-waf`)
- **User Request:** Protect public HTTPS ingress with Cloud Armor WAF, rate limiting, and TLS 1.2+.
- **Expected Resources:** `google_compute_security_policy`, `google_compute_ssl_policy`.
- **Prohibited Insecure Defaults:** `TLS_1_0` / `COMPATIBLE` SSL policy, unrestricted brute-force ingress.
- **Acceptance Criteria:** `min_tls_version == "TLS_1_2"` and WAF rules include SQLi/XSS + `rate_based_ban`.
- **Limitations:** Cloud Armor attaches to External HTTPS Load Balancers; VM-only edges require host Nginx/Envoy WAF + mTLS.

## Scenario 8: Centralized Audit Logging (`terraform-compliance-and-audit-logging`)
- **User Request:** Enable IAM Data Access Audit Logs and org-level static SA key prevention.
- **Expected Resources:** `google_project_iam_audit_config`, `google_org_policy_policy`.
- **Prohibited Insecure Defaults:** Unlogged `iam.googleapis.com` / `secretmanager.googleapis.com` data access.
- **Acceptance Criteria:** `ADMIN_READ`, `DATA_READ`, and `DATA_WRITE` enabled; `disableServiceAccountKeyCreation` enforced.
- **Limitations:** Org policy resource requires Org Policy Administrator permissions.
