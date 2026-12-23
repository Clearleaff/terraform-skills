# Terraform Skills Evaluation Suite

This directory provides a reproducible, offline evaluation suite covering one realistic engineering scenario for each of the eight Terraform skills.

## Structure
- [`scenarios/scenarios.md`](./scenarios/scenarios.md): Full specifications for all 8 scenarios (constraints, prohibited defaults, acceptance criteria, limitations).
- [`expected/`](./expected/): Validated reference HCL and native `terraform test` assertions (`mock_provider "google"`) implementing all 8 scenarios.
- [`results/offline-eval-report.txt`](./results/offline-eval-report.txt): Reproducible command output from running `terraform validate`, `terraform test`, `tflint`, and `trivy config` against `expected/`.

## Running the Evaluation Suite Offline

```bash
cd evaluations/expected
terraform init -backend=false -input=false
terraform validate
terraform test
tflint --recursive
trivy config --severity HIGH,CRITICAL --exit-code 1 .
```

## Methodology Note
- `evaluations/expected/` contains **manually prepared, validated reference configurations** used to verify that every skill's prescribed HCL patterns pass schema validation, static security scanning, and mocked plan assertions.
- Live agent-vs-baseline A/B generation comparisons are not included here because automated headless invocation of external agent CLIs (`codex`, `opencode`, `claude`, `cursor`) is not configured in this offline environment.
