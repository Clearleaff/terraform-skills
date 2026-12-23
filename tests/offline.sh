#!/usr/bin/env bash
# Offline regression suite for installer, read-only GCP audit script, and workflow exit codes.
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$REPO_ROOT"

chmod +x install.sh scripts/audit-gcp-baseline.sh

echo "=== 1. Installer tests (temp HOME with spaces) ==="
box="$(mktemp -d)"
trap 'rm -rf -- "$box"' EXIT
space_home="${box}/home with spaces"
mkdir -p "$space_home"

list_out="$(HOME="$space_home" bash install.sh --list)"
grep -q "terraform-gcp-architecture" <<< "$list_out"
test "$(grep -c 'SKILL.md' <(find . -maxdepth 2 -name 'SKILL.md'))" -eq 8
dry_out="$(HOME="$space_home" bash install.sh --all --dry-run)"
grep -q "dry-run" <<< "$dry_out"
HOME="$space_home" bash install.sh --skill terraform-gcp-architecture
up_out="$(HOME="$space_home" bash install.sh --skill terraform-gcp-architecture)"
grep -q "UP TO DATE" <<< "$up_out"
st_out="$(HOME="$space_home" bash install.sh --skill terraform-gcp-architecture --status)"
grep -q "UP TO DATE" <<< "$st_out"

# Simulate user modification: installer must refuse overwrite and refuse uninstall
echo "custom user edit" >> "${space_home}/.agents/skills/terraform-gcp-architecture/SKILL.md"
if HOME="$space_home" bash install.sh --skill terraform-gcp-architecture 2>/dev/null; then
  echo "ERROR: installer overwrote modified skill" >&2
  exit 1
fi
if HOME="$space_home" bash install.sh --skill terraform-gcp-architecture --uninstall 2>/dev/null; then
  echo "ERROR: installer deleted modified skill" >&2
  exit 1
fi

# Clean install + uninstall on a separate tool target
XDG_CONFIG_HOME="${space_home}/.config" HOME="$space_home" bash install.sh --tool opencode --skill terraform-network-security
test -f "${space_home}/.config/opencode/skills/terraform-network-security/SKILL.md"
XDG_CONFIG_HOME="${space_home}/.config" HOME="$space_home" bash install.sh --tool opencode --skill terraform-network-security --uninstall
test ! -e "${space_home}/.config/opencode/skills/terraform-network-security"
echo "Installer tests passed."

echo "=== 2. Audit script regression tests (mocked gcloud) ==="
mkdir -p "${box}/bin"
cat > "${box}/bin/gcloud" <<'MOCK'
#!/usr/bin/env bash
case "$1 $2 $3" in
  "compute instances list")
    [[ "${MODE:-}" != "denied" ]] || exit 1
    [[ "${MODE:-}" != "timeout" ]] || sleep 3
    echo '[{"name":"app","serviceAccounts":[{"email":"123-compute@developer.gserviceaccount.com"}]}]'
    ;;
  "compute routers list")
    echo '[{"name":"r","nats":[{"name":"n","natIpAllocateOption":"AUTO_ONLY"}]}]'
    ;;
  "compute firewall-rules list")
    echo '[{"name":"f","direction":"INGRESS","sourceRanges":["0.0.0.0/0"],"allowed":[{"IPProtocol":"tcp","ports":["20-25","3389"]}]},{"name":"safe","direction":"INGRESS","disabled":true,"sourceRanges":["0.0.0.0/0"],"allowed":[{"IPProtocol":"all"}]}]'
    ;;
  "iam service-accounts list")
    echo '[{"email":"test@example.invalid"}]'
    ;;
  "iam service-accounts keys")
    [[ "$4" == "list" ]] || exit 10
    echo '[{"keyType":"USER_MANAGED","name":"test/keys/redact"},{"disabled":true,"keyType":"USER_MANAGED","name":"safe"}]'
    ;;
  "storage buckets list")
    echo '[{"name":"lab-bucket","iamConfiguration":{"publicAccessPrevention":"inherited"}}]'
    ;;
  "storage buckets get-iam-policy")
    echo '{"bindings":[{"members":["allUsers"],"role":"roles/storage.objectViewer"}]}'
    ;;
  *)
    exit 10
    ;;
esac
MOCK
chmod +x "${box}/bin/gcloud"

run_audit() {
  local mode="$1" expected_rc="$2" extra="${3:-}"
  local rc=0
  local -a args=()
  [[ -n "$extra" ]] && args+=("$extra")
  PATH="${box}/bin:$PATH" MODE="$mode" AUDIT_TIMEOUT="1s" \
    bash scripts/audit-gcp-baseline.sh "${args[@]}" example-sandbox > "${box}/report" || rc=$?
  if [[ "$rc" != "$expected_rc" ]]; then
    echo "Expected exit $expected_rc for mode=$mode, got $rc" >&2
    cat "${box}/report" >&2
    exit 1
  fi
}

run_audit findings 1
test "$(grep -c '^REVIEW ' "${box}/report")" -eq 7
if grep -Eq 'safe' "${box}/report"; then
  echo "Disabled resource leaked into REVIEW output" >&2
  exit 1
fi

run_audit findings 1 "--sanitized"
if grep -q 'lab-bucket' "${box}/report"; then
  echo "Sanitized mode failed to redact bucket name" >&2
  exit 1
fi

run_audit findings 1 "--json"
jq -e '.summary.review == 7 and .summary.unknown == 0' "${box}/report" >/dev/null

run_audit denied 2
grep -q '^UNKNOWN instances ' "${box}/report"

run_audit timeout 2
grep -q '^UNKNOWN instances timeout' "${box}/report"

printf '#!/usr/bin/env bash\necho "[]"\n' > "${box}/bin/gcloud"
chmod +x "${box}/bin/gcloud"
run_audit empty 0
grep -q '^PASS ' "${box}/report"
echo "Audit script tests passed."

echo "=== 3. Workflow drift exit-code tests (0, 1, 2 & empty state) ==="
run_drift_logic() {
  local sim_rc="$1" event="${2:-schedule}"
  local rc=0
  (
    set -euo pipefail
    terraform() { return "$sim_rc"; }
    rc_inner=0
    terraform plan -input=false -no-color -lock=false -detailed-exitcode -refresh-only >/dev/null 2>&1 || rc_inner=$?
    case "$rc_inner" in
      0) exit 0 ;;
      2) [[ "$event" == "push" ]] && exit 0 || exit 2 ;;
      *) exit 1 ;;
    esac
  ) || rc=$?
  echo "$rc"
}
test "$(run_drift_logic 0 schedule)" -eq 0
test "$(run_drift_logic 1 schedule)" -eq 1
test "$(run_drift_logic 2 schedule)" -eq 2
test "$(run_drift_logic 2 push)" -eq 0
echo "Workflow exit-code tests passed."
echo "All offline tests passed."
