# GCP Hardened Network & WIF Starter

A minimal, coherent Terraform starter demonstrating a two-subnet VPC, private Shielded VM, IAP-only SSH, `MANUAL_ONLY` static Cloud NAT egress, and keyless GitHub OIDC Workload Identity Federation (WIF).

> **Trust Boundary Notice:** This starter demonstrates hardened baseline primitives, not a complete zero-trust perimeter. Specifically, outbound traffic through Cloud NAT is not L7-filtered by default; add explicit egress deny/allow firewall rules (`terraform-network-security`) before running untrusted workloads.

## Architecture

```mermaid
flowchart LR
  Op["Operator (IAP SSH)"] -->|"TCP 22 via 35.235.240.0/20"| VM["Private Shielded VM (No Public IP)"]
  VM -->|"Private Google Access"| APIs["GCP APIs"]
  VM -->|"Outbound via MANUAL_ONLY NAT"| NAT["Static Regional NAT IP"]
  GH["GitHub Actions (OIDC)"] -->|"Short-Lived WIF Token"| SA["Plan Service Account (No JSON Keys)"]
```

## Prerequisites & Required APIs

- Terraform `>= 1.10.0`
- A GCP project with billing enabled (only if applying; offline tests require no credentials)
- Required GCP APIs:
  - `compute.googleapis.com`
  - `iam.googleapis.com`
  - `iamcredentials.googleapis.com`
  - `sts.googleapis.com`

## IAM Permission Matrix (Operator / Bootstrap)

| Principal | Required Roles | Scope |
|---|---|---|
| Bootstrap Operator | `roles/compute.networkAdmin`, `roles/compute.instanceAdmin.v1`, `roles/iam.workloadIdentityPoolAdmin`, `roles/iam.serviceAccountAdmin` | Target Project |
| CI Read-Only Plan SA (`*-plan`) | `roles/viewer`, `roles/storage.objectViewer` (on state bucket) | Target Project + State Bucket |

## Offline Verification (No Cloud Credentials Required)

```bash
terraform fmt -check -recursive
terraform init -backend=false -input=false
terraform validate
terraform test
```

## Deployment & Verification (Authorized Sandbox Project Only)

```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your project_id, github_owner_id, and github_repository_id
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

After apply:
1. Verify SSH works only via Cloud IAP: `gcloud compute ssh zt-lab-app --zone=<zone> --tunnel-through-iap --project=<project_id>`
2. Verify outbound NAT IP matches `terraform output -raw outbound_ip`.

## Cleanup

```bash
terraform destroy
```

## Cost & Known Limitations

- **Cost:** `e2-micro` VM + `pd-balanced` boot disk + Cloud NAT gateway hourly fee + 1 static external IP + VPC Flow Logs ingestion. Destroy immediately after sandbox testing.
- **Limitations:** No edge reverse proxy or internal mTLS is provisioned in this minimal starter; pair with `terraform-mtls-and-edge-waf` for public ingress.
