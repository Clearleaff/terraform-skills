---
name: terraform-zero-downtime-migration
description: >-
  Execute zero-downtime Terraform migrations, immutable resource renames via
  parallel VPCs, static IP cutovers, state moved/import refactors, safe VM
  machine-type upgrades, and verified legacy cleanup. Use when migrating live
  infrastructure, renaming immutable GCP resources, or decommissioning legacy
  buckets/VMs.
---

# Terraform Zero-Downtime Migration & Safe Cleanup

Use this skill whenever modifying or replacing live production infrastructure managed by Terraform.

## 1. Parallel-VPC Cutover (Renaming Immutable Resources)

Because GCP VPCs, Subnets, VMs, Disks, Routers, NATs, and Service Accounts **cannot be renamed in-place**, never delete live infrastructure to rename it:
1. **Stage in Parallel:** Provision the new `<target>-vpc` (with a **non-overlapping CIDR**, e.g., `10.40.0.0/16` alongside `10.20.0.0/16`), new subnets, new NAT, and new VMs.
2. **Verify Before Cutover:** Deploy application workloads, internal mTLS certs, and health checks on the parallel stack; verify `200 OK` internally via IAP SSH.
3. **Transfer Static Ingress IP:** Detach the reserved static `google_compute_address` from the legacy edge VM and attach it to the new edge VM in a single `terraform apply` (or DNS TTL-lowered cutover if changing IPs).
4. **Verify Live & Drain:** Confirm TLS, DNS, and health checks on the live domain, run `terraform plan -detailed-exitcode` (`exit 0`), and only then destroy the legacy stack.

## 2. In-Place VM Machine-Type Upgrades Without IP Loss

Upgrading a VM's `machine_type` (e.g., `e2-medium` → `e2-standard-4`) stops and starts the VM:
- **Static NAT / Static Edge IP:** If Cloud NAT uses `MANUAL_ONLY` and the edge VM uses a reserved `google_compute_address`, **neither IP changes** during a machine-type resize.
- **Ephemeral IP Warning:** If an edge VM or NAT still uses an ephemeral/`AUTO_ONLY` IP, convert to a reserved static `google_compute_address` *before* resizing.
- Set `allow_stopping_for_update = true` on `google_compute_instance` so Terraform can resize cleanly.

## 3. Refactoring State Without Recreation

- **Renaming HCL identifiers / moving into modules:** Use Terraform `moved { from = ... to = ... }` blocks instead of `terraform state mv` so the change is code-reviewed and reproducible.
- **Adopting existing cloud resources:** Use Terraform `import { to = ... id = ... }` blocks (Terraform 1.5+) and run `terraform plan` to confirm `0 to add, 0 to destroy` before applying.

## 4. Verified Legacy Resource Cleanup

Never delete legacy GCS buckets, snapshots, or databases blindly:
1. **Archive First:** Sync legacy buckets to a dedicated backup bucket (`gcloud storage rsync -r gs://<legacy> gs://<backup>/legacy-snapshots/<date>/<legacy>`).
2. **Verify Byte Counts & Object Counts:** Compare `gcloud storage du -s` between source and archive before deleting the source.
3. **Preserve Expiring Snapshots:** If an automated snapshot is about to expire, create a disk from it, take a manual non-expiring snapshot, verify `READY`, and delete the temporary disk.
4. **Audit Dependencies:** Before deleting legacy Service Accounts or buckets, verify zero active IAM bindings, cron jobs, or `tfstate` references remain.
