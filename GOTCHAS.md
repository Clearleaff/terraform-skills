# Production Terraform & GCP Gotchas

Field-tested engineering notes covering common failure modes in Terraform + GCP workflows. Every example uses sanitized placeholder identifiers.

---

## 1. GCE Docker DNS vs. Metadata Endpoint (`169.254.169.254`)

- **Symptom:** DNS lookups succeed on the GCE host (`getent hosts example.org`), but containers fail with DNS timeouts.
- **Root Cause:** GCE containers often resolve DNS via `169.254.169.254` (`udp/53`, `tcp/53`). A blanket `iptables` `DOCKER-USER` drop on `169.254.169.254/32` blocks both metadata HTTP (`tcp/80`) and DNS (`53`).
- **Minimal Example:**
  ```bash
  # Broken: blocks DNS too
  iptables -I DOCKER-USER -d 169.254.169.254/32 -j DROP
  ```
- **Recommended Solution:** Allow `udp/53` and `tcp/53` before dropping `tcp/80` (and allow `tcp/80` only for explicitly permitted container bridge IPs).
- **Verification:** `docker exec <ctr> getent hosts example.org` succeeds while `docker exec <ctr> curl -fsS http://169.254.169.254/` fails for unprivileged containers.
- **Trade-offs:** Host-level `iptables` is outside VPC firewalls and must be persisted across reboots.
- **Reference:** [Compute Engine Metadata Server](https://cloud.google.com/compute/docs/troubleshooting/troubleshoot-metadata-server)

## 2. `AUTO_ONLY` vs. `MANUAL_ONLY` Cloud NAT

- **Symptom:** External SMTP relays or partner webhooks suddenly reject requests with `Unauthorized IP`.
- **Root Cause:** `AUTO_ONLY` lets Cloud NAT dynamically allocate and rotate ephemeral external IPs.
- **Recommended Solution:** Reserve regional `google_compute_address` resources and set `nat_ip_allocate_option = "MANUAL_ONLY"` on `google_compute_router_nat`.
- **Verification:** Check `terraform output outbound_ip` and confirm from an external echo endpoint.
- **Trade-offs:** Switching `AUTO_ONLY` to `MANUAL_ONLY` releases the old IP and assigns the new reserved IP; update external allowlists before cutting over.
- **Reference:** [Cloud NAT IP Addresses](https://cloud.google.com/nat/docs/public-nat)

## 3. Firewall CIDR Limits and Chunking

- **Symptom:** `terraform apply` fails when passing a large CDN/cloud IP prefix list into a single firewall rule.
- **Root Cause:** Hierarchical/network firewall policy rules (`computefirewallpolicyrule`) enforce a 256-CIDR range limit per rule; check exact quotas for your firewall resource type (`google_compute_firewall` vs `google_compute_network_firewall_policy_rule`).
- **Minimal Example:**
  ```hcl
  locals {
    cidr_chunks = { for i, block in chunklist(sort(distinct(var.cidrs)), 250) : tostring(i) => block }
  }
  ```
- **Recommended Solution:** Split IPv4 and IPv6 lists, chunk into `<= 250` blocks with `for_each`, and assign unique priorities.
- **Verification:** `terraform plan` shows indexed rules with `<= 250` ranges each.
- **Trade-offs:** Inserting a new sorted CIDR can shift subsequent chunks; use stable named groups for frequently changing lists.
- **Reference:** [Firewall Policy Rule Schema](https://cloud.google.com/config-connector/docs/reference/resource-docs/compute/computefirewallpolicyrule)

## 4. Optional Provider Attributes and Perpetual Drift

- **Symptom:** Every `terraform plan` after a clean `apply` proposes an in-place update on `google_compute_resource_policy` (for example `guest_flush = false`).
- **Root Cause:** The GCP API omits or normalizes certain default-false boolean fields, causing state vs. config mismatch.
- **Recommended Solution:** Omit default-false optional blocks unless explicitly `true`, and verify with a second `terraform plan -detailed-exitcode` (`0`).
- **Verification:** `terraform plan -detailed-exitcode` exits `0`.
- **Trade-offs:** Never use broad `ignore_changes = all` on policies, which hides real drift.
- **Reference:** [google_compute_resource_policy](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_resource_policy)

## 5. Immutable GCP Resource Names

- **Symptom:** Renaming a VPC, subnet, VM, disk, or service account in HCL plans a `destroy` + `create`.
- **Root Cause:** GCP treats resource `name` / `account_id` as immutable identifiers.
- **Recommended Solution:** Never rename live production resources in place; use parallel-VPC migration (see #6) or `moved {}` blocks only for HCL identifier refactors.
- **Verification:** Inspect `terraform plan` for `-/+` (must be replaced) before approving any apply.
- **Trade-offs:** Standardizing naming conventions (`<org>-<env>-<role>`) up front avoids costly migrations.

## 6. Parallel VPC Migration (Zero-Downtime Cutover)

- **Symptom:** You need to replace a live VPC or edge VM without downtime.
- **Root Cause:** In-place replacement drops active traffic while new VMs/TLS/proxies bootstrap.
- **Recommended Solution:** Provision a parallel VPC with non-overlapping CIDRs, deploy and verify health internally, transfer the reserved static ingress `google_compute_address` (or lower DNS TTL), verify live traffic, and only then destroy the legacy stack.
- **Verification:** `curl -fsS https://<domain>/health` returns `200` before destroying the old VPC.
- **Trade-offs:** Temporarily doubles compute/NAT cost during the staging window.

## 7. Terraform State Locking

- **Symptom:** Concurrent CI jobs fail with `Error acquiring the state lock` or corrupt state if locking is disabled.
- **Root Cause:** Two writers ran `apply` or `refresh` simultaneously, or a crashed runner left a stale lock.
- **Recommended Solution:** Use GCS native locking (enabled by default on `backend "gcs"`), enforce CI `concurrency:` groups, and use `-lock=false` only on read-only PR/drift plans.
- **Verification:** `terraform force-unlock <LOCK_ID>` only after confirming zero active runs.
- **Trade-offs:** Disabling locks on write operations risks state corruption.

## 8. Unexpected Resource Replacement (`boot_disk` Image Pinning)

- **Symptom:** `terraform plan` proposes recreating a stateful VM months after deployment.
- **Root Cause:** Referencing a floating image family (e.g., `debian-cloud/debian-12`) resolves to a newer image release over time.
- **Recommended Solution:** Pin exact image self-links or add `lifecycle { ignore_changes = [boot_disk[0].initialize_params[0].image] }` on stateful VMs.
- **Verification:** `terraform plan` shows `No changes`.
- **Trade-offs:** OS upgrades must then be handled via patching or planned blue/green rollouts.

## 9. GitHub OIDC Trust Conditions (WIF)

- **Symptom:** Any branch, fork, or unrelated repo in an organization can impersonate a GCP Service Account.
- **Root Cause:** `attribute_condition` on `google_iam_workload_identity_pool_provider` is omitted or checks only `repository_owner`.
- **Recommended Solution:** Restrict `attribute_condition` using immutable numeric `repository_owner_id`, `repository_id`, and `assertion.ref == 'refs/heads/main'`.
- **Verification:** `terraform test` asserts the presence of `repository_id` and `refs/heads/main` in `attribute_condition`.
- **Trade-offs:** Numeric IDs are less readable than org/repo names, so document them in `terraform.tfvars.example`.
- **Reference:** [GitHub Actions OIDC with GCP](https://cloud.google.com/iam/docs/workload-identity-federation-with-deployment-pipelines)

## 10. Service Account Key Elimination

- **Symptom:** Long-lived JSON keys exist on developer laptops or CI secrets.
- **Root Cause:** Legacy scripts used `gcloud iam service-accounts keys create`.
- **Recommended Solution:** Replace JSON keys with WIF (`google-github-actions/auth`), enforce `iam.disableServiceAccountKeyCreation` org policy, and audit existing keys with `scripts/audit-gcp-baseline.sh`.
- **Verification:** `gcloud iam service-accounts keys list --managed-by=user` returns `[]`.
- **Trade-offs:** External non-OIDC tools require a short-lived token broker.

## 11. Terraform Plan Exit Code Handling (`-detailed-exitcode`)

- **Symptom:** Nightly drift jobs report green even when backend auth fails or drift exists.
- **Root Cause:** Appending `|| true` or overwriting `$?` masks exit codes `1` (error) and `2` (drift).
- **Recommended Solution:** Capture `rc=0; terraform plan -refresh-only -detailed-exitcode || rc=$?` and handle `0` (clean), `2` (drift), and `*` (failure) explicitly.
- **Verification:** Test the wrapper with a local subshell returning `0`, `1`, and `2`.
- **Reference:** [Terraform Plan Exit Codes](https://developer.hashicorp.com/terraform/cli/commands/plan)

## 12. Secret Exposure Through Terraform State

- **Symptom:** Passwords, API keys, or private keys appear in plaintext inside `terraform.tfstate`.
- **Root Cause:** Terraform `sensitive = true` hides CLI output only; it still stores values in state.
- **Recommended Solution:** Provision `google_secret_manager_secret` containers in Terraform and populate secret versions out-of-band; lock down state bucket IAM and never commit `.tfstate` or `.tfvars` with secrets.
- **Verification:** `grep -i` on state/repo confirms zero raw credentials.

## 13. Provider Upgrades and Lock Files (`.terraform.lock.hcl`)

- **Symptom:** CI fails with `provider registry.terraform.io/hashicorp/google: required by this configuration` or unexpected behavior across OSes.
- **Root Cause:** `.terraform.lock.hcl` was omitted or locked only for macOS/ARM hashes.
- **Recommended Solution:** Commit `.terraform.lock.hcl` with `linux_amd64` hashes (`terraform providers lock -platform=linux_amd64`) and run `terraform init -lockfile=readonly` in CI.
- **Verification:** `terraform init -backend=false -lockfile=readonly` succeeds cleanly.

## 14. Private Bucket Access Assumptions

- **Symptom:** An IAM policy lists `allUsers` even though `public_access_prevention = "enforced"` is enabled (or vice versa).
- **Root Cause:** Policy bindings and `publicAccessPrevention` are evaluated independently; legacy ACLs can also bypass assumptions when uniform access is off.
- **Recommended Solution:** Enforce **both** `uniform_bucket_level_access = true` and `public_access_prevention = "enforced"`, and audit both fields together.
- **Verification:** Anonymous `curl -I https://storage.googleapis.com/<bucket>/<obj>` returns `403`.

## 15. `validate` vs. `plan` vs. `apply`

- **Symptom:** `terraform validate` passes, yet `terraform apply` fails on IAM, quotas, or duplicate names.
- **Root Cause:** `validate` checks HCL syntax and provider schema offline; `plan` checks state and read APIs; `apply` enforces quotas, uniqueness, and write permissions.
- **Recommended Solution:** Gate PRs with `fmt` + `validate` + `tflint` + `trivy` + mocked `terraform test`, and run authenticated `plan` before `apply`.
- **Verification:** Run `make test` locally before pushing any Terraform change.
