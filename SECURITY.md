# Security Policy

## Scope
This repository contains Terraform skills, example configurations, CI workflow templates, and a read-only audit script. It does not store or manage live cloud credentials.

## Reporting a Vulnerability
If you discover a security flaw in any Terraform example, GitHub Actions workflow, or shell script:
1. Do **not** open a public issue with exploit details.
2. Contact the maintainers privately via your organization's security contact or GitHub private vulnerability reporting.
3. Include reproduction steps and the affected file path.

## Operational Guarantees
- PR workflows run offline (`terraform init -backend=false`) with zero cloud credentials.
- `scripts/audit-gcp-baseline.sh` performs read-only `gcloud` queries only and never modifies IAM, buckets, or compute resources.
- `install.sh` never requires `sudo` and refuses to overwrite user-modified skills.
