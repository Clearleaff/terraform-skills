---
name: terraform-vm-runtime-hardening
description: >-
  Harden GCP Compute Engine VMs and container host configurations in Terraform
  using Shielded VMs, OS Login, disabled project SSH keys, CMEK disk encryption,
  and automated snapshot policies. Use when provisioning or auditing VM instances
  for production security.
---

# Terraform VM & Runtime Hardening

Use this skill to harden Compute Engine VMs at provisioning time in Terraform so hosts are resilient against privilege escalation, boot-level tampering, and SSH key sprawl.

## 1. Shielded VM Baseline (Mandatory for Production)

Always enable all three Shielded VM controls on `google_compute_instance`:
- `enable_secure_boot = true` — Prevents unsigned kernel modules/bootkits.
- `enable_vtpm = true` — Enables Measured Boot attestation.
- `enable_integrity_monitoring = true` — Alerts on boot/kernel integrity drift.

## 2. Metadata & Access Hardening

Configure `metadata` on every VM to eliminate static SSH key sprawl and backdoors:
- `enable-oslogin = "TRUE"` — Enforces IAM-controlled SSH (`roles/compute.osLogin` or `roles/compute.osAdminLogin`) with Cloud Audit Trail.
- `block-project-ssh-keys = "TRUE"` — Prevents project-wide metadata SSH keys from granting access to production VMs.
- `serial-port-enable = "FALSE"` — Disables interactive serial console access.
- `disable-legacy-endpoints = "TRUE"` — Blocks legacy `v0.1` / `v1beta1` metadata endpoints.

## 3. Storage Encryption & Backup Hygiene

- **Boot & Data Disks:** Use `pd-balanced` (or `pd-ssd` only when IOPS benchmarks require it) and attach `disk_encryption_key { kms_key_self_link = ... }` when CMEK is required.
- **Automated Snapshots:** Attach a `google_compute_resource_policy` (`snapshot_schedule_policy`) with a 7–30 day retention policy (`on_source_disk_delete = "KEEP_AUTO_SNAPSHOTS"`). Omit `snapshot_properties { guest_flush = false }` to avoid perpetual Terraform plan drift.
- **Zero Secrets in `startup-script`:** Never embed API keys, DB passwords, or tokens in `metadata.startup-script` or `metadata_startup_script` (metadata is readable locally and via GCE APIs). Fetch secrets at runtime from Secret Manager using the VM's dedicated Service Account.

## 4. Container Host Runtime Guardrails

When provisioning Docker/container hosts:
- Run application containers as non-root (`USER <uid>`), with `read_only` root filesystem where possible and `no-new-privileges:true`.
- Isolate `169.254.169.254` in `DOCKER-USER` iptables: allow `udp/53` and `tcp/53` (GCE DNS), and block `tcp/80` (Instance Metadata) for all containers except explicitly allowlisted bridge IPs that need Workload/VM ADC tokens.

## Reference
- See [shielded-vm-hcl.md](./references/shielded-vm-hcl.md) for a complete hardened `google_compute_instance` and snapshot policy HCL template.
