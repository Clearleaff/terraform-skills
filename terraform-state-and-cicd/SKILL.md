---
name: terraform-state-and-cicd
description: >-
  Configure keyless Workload Identity Federation (WIF) for Terraform CI/CD,
  eliminate configuration drift in HCL, and build plan/apply/drift-detection
  GitHub Actions pipelines. Use when setting up CI/CD for Terraform, WIF OIDC
  providers, or debugging perpetual Terraform plan diffs.
---

# Terraform State, WIF & Drift-Free CI/CD

Use this skill to run Terraform securely in CI/CD with zero static JSON keys and zero silent infrastructure drift.

## 1. Keyless CI/CD via Workload Identity Federation (WIF)

Never create or download long-lived Service Account JSON keys for CI/CD:
- Provision one `google_iam_workload_identity_pool` and `google_iam_workload_identity_pool_provider` for GitHub OIDC (`https://token.actions.githubusercontent.com`).
- Always enforce a strict `attribute_condition` restricting tokens to your organization and specific repository/branch (e.g., `assertion.repository_owner == "<org>" && assertion.repository == "<org>/<repo>"`).
- Split CI/CD Service Accounts by privilege:
  - **Plan / Drift SA:** Read-only viewer + state bucket `objectViewer` + `serviceusage.serviceUsageViewer`.
  - **Apply SA:** Scoped infra provisioning roles on the target project + state bucket `objectAdmin`.
  - **Deploy SA (Config/App):** `roles/compute.osLogin` (non-sudo) + `roles/iap.tunnelResourceAccessor` + scoped deploy wrapper (`sudo` restricted to a single immutable deploy script).

## 2. Drift-Free HCL Hygiene

Keep `terraform plan -detailed-exitcode` returning `exit 0` after every apply:
- **Avoid unstable optional blocks:** Do not set provider defaults that GCP omits or normalizes differently (e.g., omit `snapshot_properties { guest_flush = false }` on `google_compute_resource_policy` unless `true`, as GCP returns empty and causes perpetual diffs).
- **Explicit `ignore_changes`:** Only ignore fields intentionally mutated out-of-band (e.g., `metadata["ssh-keys"]` managed by OS Login, or `boot_disk[0].initialize_params[0].image` when an OS family is pinned to prevent unwanted VM recreation on image updates).
- **Lockfile & Provider Consistency:** Commit `.terraform.lock.hcl` and run `terraform init -lockfile=readonly` in CI.

## 3. Standard CI/CD Pipeline Gates

1. **PR / Plan Workflow:** `terraform fmt -check -recursive` → `terraform validate` → `terraform plan -no-color -lock=false`.
2. **Apply Workflow (Protected Main / Manual Approval):** `terraform plan -out=tfplan` → `terraform apply -auto-approve tfplan` → immediate post-apply drift check.
3. **Scheduled Drift Detection:** Run `terraform plan -detailed-exitcode`:
   - `0` = No drift (pass)
   - `1` = Error (fail & alert)
   - `2` = Drift detected (fail & alert; never auto-apply drift blindly)

## Reference
- See [wif-and-workflows.md](./references/wif-and-workflows.md) for WIF Terraform HCL and GitHub Actions workflow templates.
