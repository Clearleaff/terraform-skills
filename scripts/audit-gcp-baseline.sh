#!/usr/bin/env bash
# Read-only GCP baseline configuration assessment.
# Never modifies cloud resources, IAM, or global gcloud configuration.
# Output may contain private resource names unless --sanitized is passed.
set -uo pipefail

TIMEOUT_SEC="${AUDIT_TIMEOUT:-30s}"
JSON_MODE=0
SANITIZE_MODE=0
PROJECT=""

usage() {
  cat <<'EOF'
Usage: audit-gcp-baseline.sh [--project PROJECT_ID] [--json] [--sanitized] [--timeout 30s] [PROJECT_ID]

Read-only baseline assessment for authorized GCP projects.

Statuses:
  PASS     Check completed with no flagged configuration findings
  REVIEW   Configuration item requires operator review (does not prove compromise)
  UNKNOWN  Incomplete coverage (permission denied, API disabled, or timeout)
  ERROR    Invalid arguments, missing dependencies, or malformed tool output

Exit codes:
  0  All checks PASS (complete coverage, zero REVIEW/UNKNOWN/ERROR)
  1  At least one REVIEW finding (and zero UNKNOWN/ERROR)
  2  Incomplete coverage (UNKNOWN/ERROR), invalid usage, or missing dependencies
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --project)
      [[ $# -ge 2 ]] || { echo "ERROR missing --project value" >&2; exit 2; }
      PROJECT="$2"; shift 2 ;;
    --json)      JSON_MODE=1; shift ;;
    --sanitized) SANITIZE_MODE=1; shift ;;
    --timeout)
      [[ $# -ge 2 ]] || { echo "ERROR missing --timeout value" >&2; exit 2; }
      TIMEOUT_SEC="$2"; shift 2 ;;
    -h|--help)   usage; exit 0 ;;
    -*)
      echo "ERROR unknown option: $1" >&2; exit 2 ;;
    *)
      if [[ -z "$PROJECT" ]]; then
        PROJECT="$1"; shift
      else
        echo "ERROR unexpected argument: $1" >&2; exit 2
      fi ;;
  esac
done

if [[ -z "$PROJECT" || ! "$PROJECT" =~ ^[a-z][a-z0-9-]+$ ]]; then
  echo "ERROR valid GCP project ID required" >&2
  exit 2
fi

for tool in gcloud jq timeout; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "ERROR missing required dependency: $tool" >&2
    exit 2
  fi
done

export CLOUDSDK_CORE_DISABLE_PROMPTS=1
tmp="$(mktemp -d)" || { echo "ERROR mktemp failed" >&2; exit 2; }
trap 'rm -rf -- "$tmp"' EXIT

sanitize_id() {
  local val="$1"
  if [[ "$SANITIZE_MODE" -eq 1 ]]; then
    printf 'redacted-%s' "$(printf '%s' "$val" | sha256sum | cut -c1-8)"
  else
    printf '%s' "$val"
  fi
}

run_gcloud_array() {
  local label="$1"
  shift
  local rc=0
  timeout "$TIMEOUT_SEC" gcloud "$@" --project="$PROJECT" --format=json > "$tmp/$label.json" 2> "$tmp/$label.err" || rc=$?
  if [[ "$rc" -eq 124 ]]; then
    echo "UNKNOWN $label timeout after $TIMEOUT_SEC"
    return 1
  elif [[ "$rc" -ne 0 ]]; then
    echo "UNKNOWN $label permission_or_api_error"
    return 1
  fi
  if ! jq -er 'if type=="array" then . else error("expected array") end' "$tmp/$label.json" >/dev/null 2>&1; then
    echo "ERROR $label invalid_json_array"
    return 1
  fi
  return 0
}

check_buckets() {
  if ! run_gcloud_array buckets storage buckets list; then
    return
  fi
  local count=0 findings=0 unknowns=0
  while IFS=$'\t' read -r name pap; do
    [[ -n "$name" ]] || continue
    count=$((count + 1))
    local disp
    disp="$(sanitize_id "$name")"
    local b_rc=0
    timeout "$TIMEOUT_SEC" gcloud storage buckets get-iam-policy "gs://$name" --project="$PROJECT" --format=json > "$tmp/iam_$count.json" 2>/dev/null || b_rc=$?
    if [[ "$b_rc" -ne 0 ]] || ! jq -er 'type=="object"' "$tmp/iam_$count.json" >/dev/null 2>&1; then
      echo "UNKNOWN bucket $disp iam_policy_unreadable"
      unknowns=$((unknowns + 1))
      continue
    fi
    local matches
    matches="$(jq -r --arg d "$disp" --arg pap "$pap" '
      .bindings[]? |
      select(any(.members[]?; .=="allUsers" or .=="allAuthenticatedUsers")) |
      "REVIEW public-binding \($d) \(.role) pap=\($pap)"
    ' "$tmp/iam_$count.json")"
    if [[ -n "$matches" ]]; then
      printf '%s\n' "$matches"
      findings=$((findings + 1))
    fi
  done < <(jq -r '.[] | [.name, (.iamConfiguration.publicAccessPrevention // "unknown")] | @tsv' "$tmp/buckets.json")
  if [[ "$findings" -eq 0 && "$unknowns" -eq 0 ]]; then
    echo "PASS buckets checked=$count"
  fi
}

check_keys() {
  if ! run_gcloud_array accounts iam service-accounts list; then
    return
  fi
  local count=0 findings=0 unknowns=0
  while IFS= read -r email; do
    [[ -n "$email" ]] || continue
    count=$((count + 1))
    local disp_sa
    disp_sa="$(sanitize_id "$email")"
    local k_rc=0
    timeout "$TIMEOUT_SEC" gcloud iam service-accounts keys list --iam-account="$email" --managed-by=user --project="$PROJECT" --format=json > "$tmp/keys_$count.json" 2>/dev/null || k_rc=$?
    if [[ "$k_rc" -ne 0 ]] || ! jq -er 'type=="array"' "$tmp/keys_$count.json" >/dev/null 2>&1; then
      echo "UNKNOWN service-account-keys $disp_sa unreadable"
      unknowns=$((unknowns + 1))
      continue
    fi
    local matches
    matches="$(jq -r --arg d "$disp_sa" '
      .[] | select(.disabled!=true and .keyType=="USER_MANAGED") |
      select((.validAfterTime // "0000") <= (now|todateiso8601) and (.validBeforeTime // "9999") > (now|todateiso8601)) |
      "REVIEW user-managed-key \($d)"
    ' "$tmp/keys_$count.json")"
    if [[ -n "$matches" ]]; then
      printf '%s\n' "$matches"
      findings=$((findings + 1))
    fi
  done < <(jq -r '.[] | select(.disabled!=true) | .email' "$tmp/accounts.json")
  if [[ "$findings" -eq 0 && "$unknowns" -eq 0 ]]; then
    echo "PASS service-account-keys checked=$count"
  fi
}

check_firewalls() {
  if ! run_gcloud_array firewall compute firewall-rules list; then
    return
  fi
  local matches
  matches="$(jq -r '
    .[] | select(.disabled!=true and .direction=="INGRESS") |
    select(any(.sourceRanges[]?; .=="0.0.0.0/0" or .=="::/0")) | .name as $n |
    .allowed[]? | select(.IPProtocol as $p | ["all","tcp","6","udp","17"] | index($p)) |
    . as $a | (22,3389) as $p |
    select((($a.ports // [])|length)==0 or any($a.ports[]?; split("-")|map(tonumber)| .[0]<=$p and .[-1]>=$p)) |
    "REVIEW world-ingress \($n) \(.IPProtocol)/\($p)"
  ' "$tmp/firewall.json")"
  if [[ -n "$matches" ]]; then
    if [[ "$SANITIZE_MODE" -eq 1 ]]; then
      while IFS= read -r line; do
        local fw proto
        fw="$(awk '{print $3}' <<< "$line")"
        proto="$(awk '{print $4}' <<< "$line")"
        echo "REVIEW world-ingress $(sanitize_id "$fw") $proto"
      done <<< "$matches"
    else
      printf '%s\n' "$matches"
    fi
  else
    echo "PASS firewalls checked=$(jq 'length' "$tmp/firewall.json")"
  fi
}

check_vms() {
  if ! run_gcloud_array instances compute instances list; then
    return
  fi
  local matches
  matches="$(jq -r '
    .[] | .name as $n |
    (if (.shieldedInstanceConfig | .enableSecureBoot and .enableVtpm and .enableIntegrityMonitoring) then empty else "REVIEW shielded-settings \($n)" end),
    (.serviceAccounts[]? | select(.email|endswith("-compute@developer.gserviceaccount.com")) | "REVIEW default-compute-sa \($n)")
  ' "$tmp/instances.json")"
  if [[ -n "$matches" ]]; then
    if [[ "$SANITIZE_MODE" -eq 1 ]]; then
      while IFS= read -r line; do
        local kind vm
        kind="$(awk '{print $2}' <<< "$line")"
        vm="$(awk '{print $3}' <<< "$line")"
        echo "REVIEW $kind $(sanitize_id "$vm")"
      done <<< "$matches"
    else
      printf '%s\n' "$matches"
    fi
  else
    echo "PASS instances checked=$(jq 'length' "$tmp/instances.json")"
  fi
}

check_nat() {
  if ! run_gcloud_array routers compute routers list; then
    return
  fi
  local matches
  matches="$(jq -r '
    .[] | .name as $r | .nats[]? | select(.natIpAllocateOption=="AUTO_ONLY") |
    "REVIEW automatic-nat \($r)/\(.name)"
  ' "$tmp/routers.json")"
  if [[ -n "$matches" ]]; then
    if [[ "$SANITIZE_MODE" -eq 1 ]]; then
      while IFS= read -r line; do
        local nat_ref
        nat_ref="$(awk '{print $3}' <<< "$line")"
        echo "REVIEW automatic-nat $(sanitize_id "$nat_ref")"
      done <<< "$matches"
    else
      printf '%s\n' "$matches"
    fi
  else
    echo "PASS routers checked=$(jq 'length' "$tmp/routers.json")"
  fi
}

# Bounded concurrency across the 5 independent read-only check groups
pids=()
check_buckets > "$tmp/buckets.log" & pids+=("$!")
check_keys > "$tmp/keys.log" & pids+=("$!")
check_firewalls > "$tmp/firewalls.log" & pids+=("$!")
check_vms > "$tmp/vms.log" & pids+=("$!")
check_nat > "$tmp/nat.log" & pids+=("$!")

for pid in "${pids[@]}"; do
  wait "$pid" || echo "ERROR worker_failed" >> "$tmp/errors.log"
done

cat "$tmp"/*.log > "$tmp/all.log"

if [[ "$JSON_MODE" -eq 1 ]]; then
  jq -Rn --arg project "$(sanitize_id "$PROJECT")" '
    [inputs | select(length > 0) | capture("^(?<status>PASS|REVIEW|UNKNOWN|ERROR) (?<detail>.+)$")] as $items |
    {
      project: $project,
      summary: {
        pass: ($items | map(select(.status == "PASS")) | length),
        review: ($items | map(select(.status == "REVIEW")) | length),
        unknown: ($items | map(select(.status == "UNKNOWN")) | length),
        error: ($items | map(select(.status == "ERROR")) | length)
      },
      findings: $items
    }
  ' < "$tmp/all.log"
else
  cat "$tmp/all.log"
fi

if grep -qE '^(UNKNOWN|ERROR) ' "$tmp/all.log"; then
  exit 2
fi
if grep -q '^REVIEW ' "$tmp/all.log"; then
  exit 1
fi
exit 0
