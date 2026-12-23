---
name: terraform-storage-iam-hardening
description: >-
  Harden GCS buckets, IAM service accounts, Secret Manager access, and Terraform
  state hygiene. Use when provisioning storage buckets, auditing IAM permissions,
  disabling default service accounts, or managing secrets in Terraform.
---

# Terraform Storage, IAM & Secrets Hardening

Use this skill to enforce least-privilege IAM, private-by-default storage, and zero-plaintext secret management across Terraform projects.

## 1. GCS Bucket Security Baseline

Every `google_storage_bucket` (data, backups, artifacts, tfstate) must enforce:
- `uniform_bucket_level_access = true` (disable legacy per-object ACLs).
- `public_access_prevention = "enforced"` (unless explicitly serving a verified public CDN asset bucket).
- `versioning { enabled = true }` for critical data/backup/state buckets.
- `lifecycle_rule` for cost control (e.g., abort incomplete multipart uploads after 7 days; expire old noncurrent versions).
- **Audit Gate:** Never grant `allUsers` or `allAuthenticatedUsers` in `google_storage_bucket_iam_*`.

## 2. IAM & Service Account Hygiene

- **Disable Default Compute SA:** Once workloads use dedicated SAs, disable `<project_number>-compute@developer.gserviceaccount.com` (and verify zero active VMs/Cloud Functions/Cloud Run services depend on it first).
- **Dedicated Per-Workload SAs:** Create separate SAs for edge proxy, app runtime, and CI/CD deploy (`google_service_account`).
- **No Broad Roles:** Never assign `roles/owner` or `roles/editor` to workload or CI/CD SAs. Bind resource-level IAM (`google_storage_bucket_iam_member`, `google_secret_manager_secret_iam_member`) rather than project-wide roles wherever possible.
- **Avoid `*_iam_policy` / `*_iam_binding` on shared resources:** Prefer `*_iam_member` (additive) so Terraform does not accidentally wipe Google-managed service agent bindings.

## 3. Secrets Management (Zero Plaintext in HCL/State)

- **Never** put passwords, API keys, SMTP credentials, or OAuth secrets in `terraform.tfvars`, `locals`, or VM `metadata.startup-script`.
- Provision secret containers with `google_secret_manager_secret` in Terraform, populate secret versions out-of-band (or via secure bootstrap), and grant `roles/secretmanager.secretAccessor` **per-secret** (`google_secret_manager_secret_iam_member`) only to the runtime SA that needs it.
- Mark any sensitive Terraform variables and outputs with `sensitive = true`.
- Keep `.env` and `*.tfstate*` out of Git (`.gitignore`) and restrict local backup/secrets files to `chmod 0600`.
