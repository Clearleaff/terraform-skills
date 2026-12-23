# Contributing to Terraform Skills

Contributions that improve correctness, security defaults, or offline testability are welcome.

## Before Opening a Pull Request

1. Keep all skills and examples **project-agnostic** (use sanitized placeholder IDs such as `example-sandbox-123` and `10.72.0.0/24`).
2. Never include real project IDs, internal IPs, customer names, or credentials.
3. Run the full offline test suite locally:
   ```bash
   make test
   ```
4. Ensure every new skill includes a valid `SKILL.md` frontmatter (`name` and `description`) and clear verification/rollback steps.
5. Do not add `terraform apply` or billable cloud calls to PR workflows.
