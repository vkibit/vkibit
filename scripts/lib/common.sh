#!/usr/bin/env bash
# Common library for Oracle Data Pump export/transfer/import pipeline.

set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

fail() { echo "[ERROR] $*" >&2; exit 1; }
warn() { echo "[WARN] $*" >&2; }
info() { echo "[INFO] $*"; }

require_config() {
  local cfg="${1:-}"
  [[ -n "${cfg}" ]] || fail "Configuration file is required"
  [[ -f "${cfg}" ]] || fail "Configuration file not found: ${cfg}"
  # shellcheck source=/dev/null
  . "${cfg}"
  : "${RUN_ID:=$(date +%Y%m%d_%H%M%S)}"
  : "${WORK_ROOT:=./work}"
  : "${LOG_ROOT:=./logs}"
  : "${REPORT_ROOT:=./reports}"
  : "${MANIFEST_ROOT:=./manifests}"
  RUN_DIR="${WORK_ROOT}/${RUN_ID}"
  LOG_DIR="${LOG_ROOT}/${RUN_ID}"
  REPORT_DIR="${REPORT_ROOT}/${RUN_ID}"
  MANIFEST_DIR="${MANIFEST_ROOT}/${RUN_ID}"
  mkdir -p "${RUN_DIR}" "${LOG_DIR}" "${REPORT_DIR}" "${MANIFEST_DIR}"
  export RUN_ID RUN_DIR LOG_DIR REPORT_DIR MANIFEST_DIR
}

require_vars() {
  local missing=0 var
  for var in "$@"; do
    if [[ -z "${!var:-}" ]]; then
      warn "Missing required variable: ${var}"
      missing=1
    fi
  done
  [[ "${missing}" -eq 0 ]] || fail "Missing required configuration variables"
}

run_cmd() {
  info "+ $*"
  if [[ "${DRY_RUN:-false}" == "true" ]]; then
    return 0
  fi
  "$@"
}

run_shell() {
  info "+ $*"
  if [[ "${DRY_RUN:-false}" == "true" ]]; then
    return 0
  fi
  eval "$@"
}

remote_cmd() {
  local host="$1"; shift
  local user_prefix=""
  [[ -n "${SSH_USER:-}" ]] && user_prefix="${SSH_USER}@"
  run_shell "ssh ${SSH_OPTS:-} ${user_prefix}${host} '$*'"
}

set_oracle_env() {
  local home="$1" sid="$2"
  export ORACLE_HOME="${home}"
  export ORACLE_SID="${sid}"
  export PATH="${ORACLE_HOME}/bin:${PATH}"
}

sqlplus_run() {
  local connect="$1" sql_file="$2" output_file="$3"
  shift 3
  [[ -f "${sql_file}" ]] || fail "SQL file not found: ${sql_file}"
  info "Running SQL: ${sql_file} -> ${output_file}"
  if [[ "${DRY_RUN:-false}" == "true" ]]; then
    echo "DRY_RUN SQL ${sql_file}" > "${output_file}"
    return 0
  fi
  sqlplus -s "${connect}" @"${sql_file}" "$@" > "${output_file}"
}

checksum_file() {
  local file="$1" method="${2:-${CHECKSUM_METHOD:-cksum}}"
  case "${method}" in
    cksum) cksum "${file}" ;;
    sum) sum "${file}" ;;
    sha256)
      if command -v openssl >/dev/null 2>&1; then
        openssl dgst -sha256 "${file}"
      elif command -v sha256sum >/dev/null 2>&1; then
        sha256sum "${file}"
      else
        fail "No sha256 checksum command available"
      fi
      ;;
    *) fail "Unsupported checksum method: ${method}" ;;
  esac
}

write_status() {
  local status="$1"
  echo "${status}" > "${RUN_DIR}/status"
  info "STATUS=${status}"
}

append_kv() {
  local file="$1" key="$2" value="$3"
  printf '%s=%s\n' "${key}" "${value}" >> "${file}"
}

csv_escape() {
  printf '"%s"' "$(printf '%s' "$1" | sed 's/"/""/g')"
}

contains_csv_value() {
  local list=",$1," item=",$2,"
  [[ "${list}" == *"${item}"* ]]
}

schema_list_for_datapump() {
  printf '%s' "${SCHEMAS}" | tr '[:lower:]' '[:upper:]' | sed 's/[[:space:]]//g'
}
