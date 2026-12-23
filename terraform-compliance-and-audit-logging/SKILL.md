---
name: terraform-compliance-and-audit-logging
description: >-
  Enable GCP Data Access Audit Logs, VPC Flow Logs, firewall logging, immutable
  log sinks, organization policy guardrails, and shift-left Terraform security
  scanning (tfsec/trivy/checkov). Use when setting up production observability,
  compliance, or security gates for Terraform.
---

# Terraform Compliance, Audit Logging & Policy Guardrails

Use this skill to ensure every infrastructure change is observable, auditable, and scanned for misconfigurations before reaching production.

## 1. Cloud Audit Logs (`google_project_iam_audit_config`)

Enable `ADMIN_READ`, `DATA_READ`, and `DATA_WRITE` audit logs for high-risk services (`iam.googleapis.com`, `secretmanager.googleapis.com`, `storage.googleapis.com`, `compute.googleapis.com`)—or `allServices` when compliance requires full traceability.

## 2. Network Forensics (VPC Flow Logs & Firewall Logs)

- **Subnets:** Enable `log_config` on `google_compute_subnetwork` (`aggregation_interval = "INTERVAL_5_SEC"`, `flow_sampling = 0.5`, `metadata = "INCLUDE_ALL_METADATA"`).
- **Firewalls:** Enable `log_config { metadata = "INCLUDE_ALL_METADATA" }` on deny rules and sensitive ingress rules (such as IAP SSH) to detect port scans and unauthorized access attempts.
- **Immutable Log Sink:** Export audit & security logs via `google_logging_project_sink` to a dedicated GCS bucket with a locked `retention_policy` (`is_locked = true` in prod).

## 3. GCP Organization / Project Policy Constraints

Enforce preventive guardrails via `google_org_policy_policy` (or `google_project_organization_policy`):
- `iam.disableServiceAccountKeyCreation` — Prevents creation of static JSON SA keys.
- `compute.requireShieldedVm` — Blocks non-Shielded VM creation.
- `storage.uniformBucketLevelAccess` — Enforces uniform IAM on all new buckets.
- `compute.vmExternalIpAccess` — Restricts public IPs to approved edge proxy VMs only.

## 4. Shift-Left Security Scanning in CI

Before `terraform plan` / `terraform apply` runs in CI/CD, enforce static analysis gates:
1. `terraform fmt -check -recursive`
2. `terraform validate`
3. `tflint --recursive`
4. `trivy config --exit-code 1 --severity HIGH,CRITICAL .` (or `tfsec` / `checkov`)

## Reference
- See [audit-and-policy-hcl.md](./references/audit-and-policy-hcl.md) for IAM audit config, VPC flow logs, and org policy HCL templates.
