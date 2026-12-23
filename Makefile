.PHONY: test validate security test-install docs

SHELL := /usr/bin/env bash
export PATH := $(HOME)/.local/bin:$(PATH)

test: validate security test-install docs
	@echo "All offline repository checks passed."

validate:
	cd examples/gcp-zero-trust-starter && terraform fmt -check -recursive
	cd examples/gcp-zero-trust-starter && terraform init -backend=false -input=false -lockfile=readonly
	cd examples/gcp-zero-trust-starter && terraform validate
	cd examples/gcp-zero-trust-starter && terraform test
	cd evaluations/expected && terraform fmt -check -recursive
	cd evaluations/expected && terraform init -backend=false -input=false -lockfile=readonly
	cd evaluations/expected && terraform validate
	cd evaluations/expected && terraform test

security:
	cd examples/gcp-zero-trust-starter && tflint --recursive
	cd examples/gcp-zero-trust-starter && trivy config --severity HIGH,CRITICAL --exit-code 1 .
	cd evaluations/expected && tflint --recursive
	cd evaluations/expected && trivy config --severity HIGH,CRITICAL --exit-code 1 .
	shellcheck install.sh scripts/audit-gcp-baseline.sh tests/offline.sh
	actionlint .github/workflows/*.yml

test-install:
	bash tests/offline.sh

docs:
	python3 -c 'import yaml, glob; [yaml.safe_load(open(f)) for f in glob.glob(".github/workflows/*.yml") + glob.glob(".github/ISSUE_TEMPLATE/*.yml") + [".github/dependabot.yml"]]; print("YAML valid")'
	python3 -c 'import pathlib; [ (lambda p: (assert_ := p.read_text().startswith("---\n"), (_ for _ in ()).throw(ValueError(p)) if not assert_ else None))(pathlib.Path(f)) for f in pathlib.Path(".").rglob("SKILL.md") ]; print("SKILL.md frontmatter valid")'
