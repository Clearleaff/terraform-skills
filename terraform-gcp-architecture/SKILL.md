---
name: terraform-gcp-architecture
description: >-
  Design and structure production-grade, project-agnostic Terraform repositories
  and GCP infrastructure architectures. Use when starting a new Terraform codebase,
  bootstrapping remote GCS state, defining module boundaries, or reviewing infra
  architecture for security, quotas, and cost.
---

# Terraform Infrastructure & Architecture

Use this skill to design modular, drift-free, project-agnostic Terraform architectures.

## 1. Repository & Layer Separation

Separate **state bootstrap** from **workload environments** and **reusable modules**:

```text
infra/
├── bootstrap-tfstate/          # Local state once -> creates encrypted, versioned GCS state bucket
├── modules/                    # Pure, project-agnostic reusable modules
│   ├── vpc-network/
│   ├── cloud-nat/
│   ├── firewall/
│   ├── edge-proxy-vm/
│   ├── private-app-vm/
│   ├── gcs-bucket/
│   └── iam-wif/
└── environments/
    └── <env>/                  # Thin composition layer (dev, staging, prod)
        ├── main.tf
        ├── variables.tf
        ├── outputs.tf
        ├── versions.tf
        └── terraform.tfvars    # Non-secret environment parameters only
```

### Design Rules
- **Never hardcode** project IDs, domains, static IPs, or repo names inside `modules/`. Pass them as validated `variable` blocks.
- **Pin versions** in `versions.tf` (`required_version >= "1.6.0"`, provider minor versions `~> 6.0`).
- **Tag & label everything** with `environment`, `managed_by = "terraform"`, `service`, and `owner` via a shared `locals.common_labels` map.

## 2. Remote State Bootstrap (`bootstrap-tfstate`)

Bootstrap the Terraform state bucket first with local state, then configure `backend "gcs"` in every environment:
- Enable `uniform_bucket_level_access = true`.
- Enforce `public_access_prevention = "enforced"`.
- Enable `versioning { enabled = true }` and a `lifecycle_rule` to expire noncurrent versions after 30–90 days.
- Set `lifecycle { prevent_destroy = true }` on the state bucket.
- Use distinct `prefix` values per environment/layer (e.g., `env/prod`, `env/staging`).

## 3. GCP Resource Immutability & Naming

Compute Engine VMs, VPCs, Subnets, Disks, Cloud Routers, Cloud NATs, and Service Accounts have **immutable names**—renaming them in HCL forces destroy + recreate.
- Standardize naming up front: `<org>-<env>-<role>` (e.g., `acme-prod-vpc`, `acme-prod-edge-vm`, `acme-prod-nat`).
- If an existing live resource must be renamed, use the `terraform-zero-downtime-migration` skill instead of renaming in place.

## 4. Pre-Flight Quota & Cost Checks

Before running `terraform apply` on a new region or environment:
1. **Disk & CPU Quotas:** Verify regional `SSD_TOTAL_GB`, `CPUS`, and `IN_USE_ADDRESSES` (`gcloud compute regions describe <region>`). Prefer `pd-balanced` over `pd-ssd` for data disks unless IOPS benchmarks require `pd-ssd`.
2. **Cloud NAT Cost Model:** Account for per-VM gateway hours + static external IP hourly cost + per-GiB data processing (never assume NAT is free).
3. **Validation Gate:** Always run `terraform fmt -check -recursive`, `terraform validate`, and `terraform plan -out=tfplan` before applying.

## Reference
- See [module-blueprint.md](./references/module-blueprint.md) for production `versions.tf`, `backend`, `variable` validation, and `bootstrap-tfstate` HCL skeletons.
