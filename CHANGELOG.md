# Changelog

## [1.0.0] - 2026-12-23
### Added
- Eight project-agnostic Terraform & GCP security skills (`terraform-gcp-architecture`, `terraform-network-security`, `terraform-state-and-cicd`, `terraform-zero-downtime-migration`, `terraform-storage-iam-hardening`, `terraform-vm-runtime-hardening`, `terraform-mtls-and-edge-waf`, `terraform-compliance-and-audit-logging`).
- Runnable `examples/gcp-zero-trust-starter/` with `terraform test` mock-provider assertions.
- Reproducible `evaluations/` suite covering all eight Terraform skills.
- SHA-pinned `.github/workflows/terraform-pr-check.yml` and `.github/workflows/terraform-drift-cron.yml`.
- Read-only `scripts/audit-gcp-baseline.sh` with `--json`, `--sanitized`, and mocked regression tests.
- Universal idempotent `install.sh` supporting `--list`, `--all`, `--tool`, `--skill`, `--status`, `--update`, `--uninstall`, and `--dry-run`.
- `GOTCHAS.md` covering 15 production Terraform/GCP pitfalls.
