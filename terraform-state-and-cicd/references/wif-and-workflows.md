# WIF & GitHub Actions Terraform Templates

## GitHub OIDC Workload Identity Federation (Terraform)

```hcl
resource "google_iam_workload_identity_pool" "github" {
  project                   = var.project_id
  workload_identity_pool_id = "${var.name_prefix}-github-pool"
  display_name              = "GitHub Actions Pool"
}

resource "google_iam_workload_identity_pool_provider" "github" {
  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github-oidc"
  display_name                       = "GitHub OIDC Provider"

  attribute_mapping = {
    "google.subject"          = "assertion.sub"
    "attribute.actor"         = "assertion.actor"
    "attribute.repository_id" = "assertion.repository_id"
    "attribute.ref"           = "assertion.ref"
  }

  attribute_condition = "assertion.repository_owner_id == '${var.github_owner_id}' && assertion.repository_id == '${var.github_repository_id}' && assertion.ref == 'refs/heads/main'"

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

resource "google_service_account_iam_member" "wif_bind" {
  service_account_id = google_service_account.tf_apply.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository_id/${var.github_repository_id}"
}
```

## Drift Check Step (GitHub Actions)

```yaml
- name: Terraform Drift Check
  id: drift
  working-directory: ${{ env.TF_DIR }}
  run: |
    set +e
    terraform plan -detailed-exitcode -no-color -input=false
    code=$?
    set -e
    if [ "$code" -eq 0 ]; then
      echo "Zero infrastructure drift."
      exit 0
    elif [ "$code" -eq 2 ]; then
      echo "::error::Infrastructure drift detected!"
      exit 2
    else
      echo "::error::Terraform plan failed with exit code $code"
      exit "$code"
    fi
```
