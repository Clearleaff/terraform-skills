# Terraform Production Skills & Field Kit

Project-agnostic Terraform security skills, CI/CD drift gates, a runnable GCP starter, a read-only baseline audit script, and production gotchas for Platform Engineers and AI coding agents.

## Why This Exists

AI coding agents and hurried copy-paste templates frequently ship insecure or fragile Terraform: ephemeral `AUTO_ONLY` Cloud NAT IPs, static service account JSON keys, `0.0.0.0/0` SSH, perpetual plan drift, and masked CI exit codes. This repository packages battle-tested guardrails into eight reusable Terraform skills and runnable offline-verifiable tooling.

**Who should use this:** Platform engineers, DevOps teams, and developers using **Antigravity**, **OpenCode**, **Codex**, **Claude Code**, or **Cursor** who want secure, drift-free Terraform defaults without cloud-credential friction during local testing.

## Use This Template / Quick Start (Zero Cloud Credentials Required)

Click **Use this template** on [Clearleaff/terraform-skills](https://github.com/Clearleaff/terraform-skills) or clone directly:

```bash
git clone https://github.com/Clearleaff/terraform-skills.git
cd terraform-skills

# 1. Inspect available skills and install globally into ~/.agents/skills
./install.sh --list
./install.sh --all

# 2. Run all offline checks (Terraform validate/test, TFLint, Trivy, ShellCheck, Actionlint)
make test
```

Example verified offline output:

```text
baseline.tftest.hcl... pass (Success! 2 passed, 0 failed.)
scenarios.tftest.hcl... pass (Success! 1 passed, 0 failed.)
Trivy Misconfigurations: 0
Installer tests passed.
Audit script tests passed.
Workflow exit-code tests passed.
All offline repository checks passed.
```

## Architecture Overview

```mermaid
flowchart LR
  Dev["Engineer / AI Agent"] -->|"Reads SKILL.md"| Skills["8 Terraform Skills"]
  Dev -->|"PR Push"| PR["terraform-pr-check.yml (Offline: fmt, validate, tflint, trivy, mock test)"]
  Main["Main / Nightly Cron"] -->|"OIDC WIF (No JSON Keys)"| Drift["terraform-drift-cron.yml (-refresh-only -detailed-exitcode)"]
  Starter["examples/gcp-zero-trust-starter"] -->|"2-Subnet VPC + MANUAL_ONLY NAT + IAP SSH + Shielded VM"| GCP["Target GCP Project"]
  Audit["scripts/audit-gcp-baseline.sh"] -->|"Read-Only Inventory"| GCP
```

## Resource Navigation

| Area | Location | Purpose |
|---|---|---|
| Terraform Skills (`8`) | [`terraform-*/SKILL.md`](./terraform-gcp-architecture/SKILL.md) | Reusable architecture, NAT, WIF, migration, IAM, Shielded VM, WAF, audit rules |
| Runnable Starter | [`examples/gcp-zero-trust-starter/`](./examples/gcp-zero-trust-starter/README.md) | 2-subnet VPC, `MANUAL_ONLY` NAT, IAP SSH, Shielded VM, WIF + `terraform test` |
| Evaluation Suite | [`evaluations/`](./evaluations/README.md) | 8 reproducible scenario specs, validated reference HCL, and test output |
| CI/CD Security Gates | [`.github/workflows/`](./.github/workflows/terraform-pr-check.yml) | Offline PR checks + OIDC WIF drift cron ([adoption guide](./docs/workflow-adoption.md)) |
| Read-Only Audit | [`scripts/audit-gcp-baseline.sh`](./scripts/audit-gcp-baseline.sh) | `PASS`/`REVIEW`/`UNKNOWN`/`ERROR` baseline check with `--json` & `--sanitized` |
| Production Gotchas | [`GOTCHAS.md`](./GOTCHAS.md) | 15 real-world Terraform/GCP failure modes, fixes, and verification |
| Universal Installer | [`install.sh`](./install.sh) | Idempotent `--list`, `--all`, `--tool`, `--update`, `--uninstall` with conflict protection |

## Available Terraform Skills

| Skill | Focus |
|---|---|
| [`terraform-gcp-architecture`](./terraform-gcp-architecture/SKILL.md) | Bootstrap vs environment layout, module boundaries, quota/cost pre-flight checks |
| [`terraform-network-security`](./terraform-network-security/SKILL.md) | 2-subnet VPC, `MANUAL_ONLY` static Cloud NAT, IAP SSH, chunked CIDR rules, Docker DNS guardrail |
| [`terraform-state-and-cicd`](./terraform-state-and-cicd/SKILL.md) | Keyless GitHub OIDC WIF, least-privilege SA split, drift-free HCL, `-detailed-exitcode` |
| [`terraform-zero-downtime-migration`](./terraform-zero-downtime-migration/SKILL.md) | Parallel-VPC cutovers, static IP transfer, `moved`/`import` blocks, verified bucket cleanup |
| [`terraform-storage-iam-hardening`](./terraform-storage-iam-hardening/SKILL.md) | GCS `public_access_prevention`, default SA disablement, Secret Manager per-secret IAM |
| [`terraform-vm-runtime-hardening`](./terraform-vm-runtime-hardening/SKILL.md) | Shielded VMs (Secure Boot + vTPM), OS Login, disabled project SSH keys, snapshot policies |
| [`terraform-mtls-and-edge-waf`](./terraform-mtls-and-edge-waf/SKILL.md) | Cloud Armor WAF, `TLS_1_2`+ SSL policies, zero-trust internal mTLS |
| [`terraform-compliance-and-audit-logging`](./terraform-compliance-and-audit-logging/SKILL.md) | Data Access Audit Logs, VPC Flow Logs, Org Policies, shift-left `trivy`/`tflint` gates |

## Agent Compatibility Matrix

| Agent / Tool | Install Target (`./install.sh --tool ...`) | Discovery Path |
|---|---|---|
| Shared Standard (Codex, Antigravity, OpenCode) | `shared` (default) | `~/.agents/skills/` |
| Google Antigravity | `antigravity` | `~/.gemini/config/skills/` |
| OpenCode | `opencode` | `~/.config/opencode/skills/` |
| Codex | `codex` | `~/.codex/skills/` |
| Claude Code | `claude` | `~/.claude/skills/` |
| Cursor | `cursor` | `~/.cursor/skills/` |

## Runnable Starter, CI Workflows & Audit Utility

- **Starter Example:** [`examples/gcp-zero-trust-starter/`](./examples/gcp-zero-trust-starter/README.md) — Verified offline via `terraform validate` and `terraform test` (`mock_provider "google"`).
- **CI/CD Workflows:** [`.github/workflows/terraform-pr-check.yml`](./.github/workflows/terraform-pr-check.yml) and [`.github/workflows/terraform-drift-cron.yml`](./.github/workflows/terraform-drift-cron.yml) — See [Workflow Adoption Guide](./docs/workflow-adoption.md).
- **Read-Only GCP Audit:** `./scripts/audit-gcp-baseline.sh --project <PROJECT_ID> [--json] [--sanitized]` — Checks public buckets, `0.0.0.0/0` SSH/RDP, active user-managed SA keys, `AUTO_ONLY` NATs, non-Shielded VMs, and default compute SA usage (`0` = PASS, `1` = REVIEW, `2` = UNKNOWN/ERROR).
- **Field Guide:** [`GOTCHAS.md`](./GOTCHAS.md) — 15 production Terraform & GCP pitfalls with root causes, fixes, and verification steps.

## Prerequisites, Security Boundaries & Limitations

- **Offline Testing Prerequisites:** `terraform >= 1.10`, `python3`, `jq`, `bash`, and optionally `tflint`, `trivy`, `shellcheck`, `actionlint`.
- **Security Boundaries:** Untrusted PR checks never receive cloud credentials. `audit-gcp-baseline.sh` is strictly read-only and never reports a project clean when permissions return `UNKNOWN`.
- **Known Limitations:** The starter example does not include an L7 egress proxy; add explicit egress deny/allow rules from `terraform-network-security` for strict egress control.

## Contributing & License

See [CONTRIBUTING.md](./CONTRIBUTING.md), [SECURITY.md](./SECURITY.md), and [CODE_OF_CONDUCT.md](./CODE_OF_CONDUCT.md). Released under the [MIT License](./LICENSE).
