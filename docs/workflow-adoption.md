# Adopting the Terraform CI/CD Security Gates

These two workflows separate **untrusted offline PR checks** from **authenticated GCP plan/drift runs**.

## 1. Security Model
- **Pull Requests (`terraform-pr-check.yml`):** Never receive cloud credentials or `id-token: write`. Runs `fmt`, `validate`, `tflint`, `trivy config` (fails on `HIGH`/`CRITICAL`), and mocked `terraform test`.
- **Main Push & Daily Schedule (`terraform-drift-cron.yml`):** Authenticates via GitHub OIDC + GCP Workload Identity Federation (zero JSON keys) inside a protected `terraform-read` environment using a read-only plan service account.
- **No Unredacted Public Logs:** Plan output is redirected to `/dev/null` in public CI logs; only the exit status (`0`, `1`, or `2`) is surfaced in `$GITHUB_STEP_SUMMARY`.

## 2. Required Repository Variables
Set these under **Settings -> Secrets and variables -> Actions -> Variables**:

| Variable | Example | Purpose |
|---|---|---|
| `TF_PLAN_ENABLED` | `true` | Enables authenticated plan/drift jobs |
| `GCP_PROJECT_ID` | `example-sandbox-123` | Target GCP project ID |
| `GCP_WIF_PROVIDER` | `projects/123/locations/global/workloadIdentityPools/...` | WIF provider resource name |
| `GCP_PLAN_SA` | `zt-lab-plan@example-sandbox-123.iam.gserviceaccount.com` | Read-only plan service account |
| `TF_STATE_BUCKET` | `example-sandbox-123-tfstate` | Existing GCS remote state bucket |

## 3. Required Environment & Permissions
1. Create a GitHub Actions environment named `terraform-read` restricted to `main`.
2. Grant `GCP_PLAN_SA` read-only project viewer + `roles/storage.objectViewer` on `TF_STATE_BUCKET`.
3. Update `ROOT` / `working-directory` in both workflows to match your Terraform root path.
