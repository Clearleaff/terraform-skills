#!/usr/bin/env bash
# Universal, idempotent skill installer for Antigravity, OpenCode, Codex, Claude Code, and Cursor.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
MANIFEST_FILE=".terraform-skills-manifest.sha256"

TOOL="shared"
MODE="install"
DRY_RUN=0
INSTALL_ALL=0
declare -a SELECTED_SKILLS=()

usage() {
  cat <<'EOF'
Usage: install.sh [OPTIONS]

Install, update, inspect, or uninstall reusable skills from this repository.

Options:
  --list                List all available skills in this repository
  --all                 Select all available skills
  --skill <name>        Select a specific skill (repeatable)
  --tool <target>       Target tool: shared (default), antigravity, opencode, codex, claude, cursor
  --status              Show installation status for the selected tool/skills
  --update              Update installed skills if unmodified by user (or install if missing)
  --uninstall           Remove skills installed by this installer (preserves user-modified files)
  --dry-run             Show planned actions without modifying the filesystem
  -h, --help            Show this help message

Default target:
  shared -> ${HOME}/.agents/skills (recommended shared standard for Codex, Antigravity, OpenCode)
EOF
}

resolve_target_dir() {
  local tool="$1"
  case "$tool" in
    shared)      printf '%s\n' "${HOME}/.agents/skills" ;;
    codex)       printf '%s\n' "${HOME}/.codex/skills" ;;
    antigravity) printf '%s\n' "${HOME}/.gemini/config/skills" ;;
    opencode)    printf '%s\n' "${XDG_CONFIG_HOME:-${HOME}/.config}/opencode/skills" ;;
    claude)      printf '%s\n' "${HOME}/.claude/skills" ;;
    cursor)      printf '%s\n' "${HOME}/.cursor/skills" ;;
    *)
      echo "Error: Unsupported tool '$tool'. Choose: shared, codex, antigravity, opencode, claude, cursor." >&2
      exit 2
      ;;
  esac
}

discover_skills() {
  local dir
  if [[ -d "${SCRIPT_DIR}/skills" ]]; then
    for dir in "${SCRIPT_DIR}/skills"/*; do
      [[ -f "${dir}/SKILL.md" ]] && printf '%s\t%s\n' "$(basename -- "$dir")" "$dir"
    done
  fi
  for dir in "${SCRIPT_DIR}"/terraform-*; do
    [[ -f "${dir}/SKILL.md" ]] && printf '%s\t%s\n' "$(basename -- "$dir")" "$dir"
  done
}

find_skill_path() {
  local wanted="$1" dir
  if [[ -d "${SCRIPT_DIR}/skills" ]]; then
    for dir in "${SCRIPT_DIR}/skills"/*; do
      if [[ -f "${dir}/SKILL.md" && "$(basename -- "$dir")" == "$wanted" ]]; then
        printf '%s\n' "$dir"
        return 0
      fi
    done
  fi
  for dir in "${SCRIPT_DIR}"/terraform-*; do
    if [[ -f "${dir}/SKILL.md" && "$(basename -- "$dir")" == "$wanted" ]]; then
      printf '%s\n' "$dir"
      return 0
    fi
  done
  return 1
}

compute_dir_manifest() {
  local dir="$1"
  (
    cd -- "$dir"
    find . -type f ! -name "$MANIFEST_FILE" -print0 | sort -z | xargs -0 sha256sum
  )
}

dest_is_unmodified() {
  local dest="$1"
  if [[ ! -f "${dest}/${MANIFEST_FILE}" ]]; then
    return 1
  fi
  local current expected
  current="$(compute_dir_manifest "$dest")"
  expected="$(cat "${dest}/${MANIFEST_FILE}")"
  [[ "$current" == "$expected" ]]
}

copy_skill() {
  local src="$1" dest="$2"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] Would install/update -> ${dest}"
    return 0
  fi
  rm -rf -- "$dest"
  mkdir -p -- "$dest"
  cp -R "${src}/." "${dest}/"
  compute_dir_manifest "$dest" > "${dest}/${MANIFEST_FILE}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --list)        MODE="list"; shift ;;
    --status)      MODE="status"; shift ;;
    --update)      MODE="update"; shift ;;
    --uninstall)   MODE="uninstall"; shift ;;
    --all)         INSTALL_ALL=1; shift ;;
    --dry-run)     DRY_RUN=1; shift ;;
    --tool)
      [[ $# -ge 2 ]] || { echo "Error: --tool requires an argument." >&2; exit 2; }
      TOOL="$2"; shift 2 ;;
    --skill)
      [[ $# -ge 2 ]] || { echo "Error: --skill requires an argument." >&2; exit 2; }
      SELECTED_SKILLS+=("$2"); shift 2 ;;
    -h|--help)     usage; exit 0 ;;
    *)
      echo "Error: Unknown option '$1'. Run with --help for usage." >&2
      exit 2 ;;
  esac
done

if [[ "$MODE" == "list" ]]; then
  echo "Available skills:"
  while IFS=$'\t' read -r name path; do
    echo "  - ${name} (${path})"
  done < <(discover_skills | sort)
  exit 0
fi

TARGET_ROOT="$(resolve_target_dir "$TOOL")"

if [[ "$INSTALL_ALL" -eq 1 ]]; then
  SELECTED_SKILLS=()
  while IFS=$'\t' read -r name _; do
    SELECTED_SKILLS+=("$name")
  done < <(discover_skills | sort)
elif [[ ${#SELECTED_SKILLS[@]} -eq 0 ]]; then
  if [[ "$MODE" == "status" ]]; then
    while IFS=$'\t' read -r name _; do
      SELECTED_SKILLS+=("$name")
    done < <(discover_skills | sort)
  else
    echo "Error: Specify --all or --skill <name> (use --list to inspect available skills)." >&2
    exit 2
  fi
fi

if [[ "$MODE" == "install" || "$MODE" == "update" ]]; then
  if [[ "$DRY_RUN" -eq 0 ]]; then
    mkdir -p -- "$TARGET_ROOT"
  fi
fi

EXIT_CODE=0

for skill_name in "${SELECTED_SKILLS[@]}"; do
  if ! src_path="$(find_skill_path "$skill_name")"; then
    echo "Error: Skill '${skill_name}' not found in repository." >&2
    exit 2
  fi
  dest_path="${TARGET_ROOT}/${skill_name}"

  case "$MODE" in
    status)
      if [[ ! -e "$dest_path" && ! -L "$dest_path" ]]; then
        echo "NOT INSTALLED: ${skill_name} -> ${dest_path}"
      elif [[ -L "$dest_path" ]]; then
        echo "SYMLINKED:     ${skill_name} -> $(readlink -f "$dest_path")"
      elif diff -qr -x "$MANIFEST_FILE" "$src_path" "$dest_path" >/dev/null 2>&1; then
        echo "UP TO DATE:    ${skill_name} -> ${dest_path}"
      elif dest_is_unmodified "$dest_path"; then
        echo "OUTDATED:      ${skill_name} -> ${dest_path} (safe to --update)"
      else
        echo "MODIFIED:      ${skill_name} -> ${dest_path} (local user changes detected)"
      fi
      ;;
    install|update)
      if [[ ! -e "$dest_path" && ! -L "$dest_path" ]]; then
        copy_skill "$src_path" "$dest_path"
        echo "INSTALLED: ${skill_name} -> ${dest_path}"
      elif diff -qr -x "$MANIFEST_FILE" "$src_path" "$dest_path" >/dev/null 2>&1; then
        if [[ "$DRY_RUN" -eq 0 && ! -f "${dest_path}/${MANIFEST_FILE}" ]]; then
          compute_dir_manifest "$dest_path" > "${dest_path}/${MANIFEST_FILE}"
        fi
        echo "UP TO DATE: ${skill_name} -> ${dest_path}"
      elif [[ "$MODE" == "update" ]] && dest_is_unmodified "$dest_path"; then
        copy_skill "$src_path" "$dest_path"
        echo "UPDATED: ${skill_name} -> ${dest_path}"
      else
        echo "CONFLICT: ${dest_path} exists with local modifications or unmanaged files. Skipping to preserve user changes." >&2
        EXIT_CODE=1
      fi
      ;;
    uninstall)
      if [[ ! -e "$dest_path" && ! -L "$dest_path" ]]; then
        echo "NOT INSTALLED: ${skill_name}"
      elif [[ -L "$dest_path" ]] || dest_is_unmodified "$dest_path"; then
        if [[ "$DRY_RUN" -eq 1 ]]; then
          echo "[dry-run] Would remove ${dest_path}"
        else
          rm -rf -- "$dest_path"
          echo "UNINSTALLED: ${skill_name} (${dest_path})"
        fi
      else
        echo "CONFLICT: ${dest_path} has local modifications or no ownership manifest. Refusing to delete." >&2
        EXIT_CODE=1
      fi
      ;;
  esac
done

exit "$EXIT_CODE"
