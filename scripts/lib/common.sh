#!/usr/bin/env bash
# Common library for Oracle Data Pump export/transfer/import pipeline.
# Production objectives: fail fast, avoid secret leakage, keep artifacts private,
# validate operator input, and make every stage auditable.

set -o pipefail
umask 077

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

fail() { echo "[ERROR] $*" >&2; exit 1; }
warn() { echo "[WARN] $*" >&2; }
info() { echo "[INFO] $*"; }

bool_is_true() { [[ "${1:-false}" == "true" || "${1:-false}" == "TRUE" || "${1:-false}" == "1" || "${1:-false}" == "yes" ]]; }

safe_name() {
  local value="$1" label="$2"
  [[ "${value}" =~ ^[A-Za-z0-9_.-]+$ ]] || fail "Invalid ${label}: ${value}. Allowed characters: A-Z a-z 0-9 _ . -"
}

safe_oracle_identifier() {
  local value="$1" label="$2"
  [[ "${value}" =~ ^[A-Za-z][A-Za-z0-9_$#]*$ ]] || fail "Invalid Oracle identifier for ${label}: ${value}"
}

validate_csv_identifiers() {
  local csv="$1" label="$2" item
  [[ -n "${csv}" ]] || fail "${label} cannot be empty"
  IFS=',' read -r -a _items <<< "${csv}"
  for item in "${_items[@]}"; do
    item="$(printf '%s' "${item}" | tr -d '[:space:]')"
    safe_oracle_identifier "${item}" "${label}"
  done
}

validate_remap_list() {
  local value="$1" label="$2" pair left right
  [[ -z "${value}" ]] && return 0
  IFS=',' read -r -a _pairs <<< "${value}"
  for pair in "${_pairs[@]}"; do
    pair="$(printf '%s' "${pair}" | tr -d '[:space:]')"
    [[ "${pair}" == *:* ]] || fail "Invalid ${label} remap '${pair}', expected OLD:NEW"
    left="${pair%%:*}"; right="${pair#*:}"
    safe_oracle_identifier "${left}" "${label} source"
    safe_oracle_identifier "${right}" "${label} target"
  done
}

validate_directory_path() {
  local path="$1" label="$2"
  [[ "${path}" == /* || "${path}" == ./* || "${path}" == ../* ]] || fail "${label} must be an absolute or explicit relative path: ${path}"
  [[ "${path}" != *"'"* && "${path}" != *'"'* && "${path}" != *';'* && "${path}" != *'`'* ]] || fail "Unsafe characters in ${label}: ${path}"
}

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
  : "${STRICT_MODE:=true}"
  : "${ALLOW_SYSDBA_CONNECT:=false}"
  : "${ALLOW_DESTRUCTIVE_IMPORT:=false}"
  : "${ALLOW_INLINE_PASSWORDS:=false}"
  : "${REQUIRE_CHANGE_TICKET:=true}"
  validate_config
  RUN_DIR="${WORK_ROOT}/${RUN_ID}"
  LOG_DIR="${LOG_ROOT}/${RUN_ID}"
  REPORT_DIR="${REPORT_ROOT}/${RUN_ID}"
  MANIFEST_DIR="${MANIFEST_ROOT}/${RUN_ID}"
  mkdir -p "${RUN_DIR}" "${LOG_DIR}" "${REPORT_DIR}" "${MANIFEST_DIR}"
  chmod 700 "${RUN_DIR}" "${LOG_DIR}" "${REPORT_DIR}" "${MANIFEST_DIR}" 2>/dev/null || true
  export RUN_ID RUN_DIR LOG_DIR REPORT_DIR MANIFEST_DIR
}

validate_config() {
  safe_name "${RUN_ID}" "RUN_ID"
  safe_name "${MIGRATION_NAME:-migration}" "MIGRATION_NAME"
  validate_csv_identifiers "${SCHEMAS:-}" "SCHEMAS"
  safe_oracle_identifier "${SOURCE_DATAPUMP_DIR_NAME:-DP}" "SOURCE_DATAPUMP_DIR_NAME"
  safe_oracle_identifier "${TARGET_DATAPUMP_DIR_NAME:-DP}" "TARGET_DATAPUMP_DIR_NAME"
  validate_directory_path "${SOURCE_DATAPUMP_PATH:-/tmp}" "SOURCE_DATAPUMP_PATH"
  validate_directory_path "${TARGET_DATAPUMP_PATH:-/tmp}" "TARGET_DATAPUMP_PATH"
  validate_remap_list "${REMAP_SCHEMA:-}" "REMAP_SCHEMA"
  validate_remap_list "${REMAP_TABLESPACE:-}" "REMAP_TABLESPACE"
  case "${TRANSFER_METHOD:-scp}" in scp|sftp|rsync|shared_fs) ;; *) fail "Invalid TRANSFER_METHOD=${TRANSFER_METHOD}" ;; esac
  case "${ROW_COUNT_MODE:-FAST}" in FAST|BALANCED|FULL) ;; *) fail "Invalid ROW_COUNT_MODE=${ROW_COUNT_MODE}" ;; esac
  case "${CHECKSUM_METHOD:-cksum}" in cksum|sum|sha256) ;; *) fail "Invalid CHECKSUM_METHOD=${CHECKSUM_METHOD}" ;; esac
  case "${COMPRESSION_MODE:-NONE}" in NONE|METADATA_ONLY|DATA_ONLY|ALL) ;; *) fail "Invalid COMPRESSION_MODE=${COMPRESSION_MODE}" ;; esac
  case "${TABLE_EXISTS_ACTION:-SKIP}" in SKIP|APPEND|TRUNCATE|REPLACE) ;; *) fail "Invalid TABLE_EXISTS_ACTION=${TABLE_EXISTS_ACTION}" ;; esac
  case "${TRANSFORM_SEGMENT_ATTRIBUTES:-N}" in Y|N) ;; *) fail "Invalid TRANSFORM_SEGMENT_ATTRIBUTES=${TRANSFORM_SEGMENT_ATTRIBUTES}" ;; esac
  [[ "${EXPORT_PARALLEL:-1}" =~ ^[0-9]+$ && "${EXPORT_PARALLEL:-1}" -ge 1 ]] || fail "EXPORT_PARALLEL must be a positive integer"
  [[ "${IMPORT_PARALLEL:-1}" =~ ^[0-9]+$ && "${IMPORT_PARALLEL:-1}" -ge 1 ]] || fail "IMPORT_PARALLEL must be a positive integer"
  [[ "${TRANSFER_PARALLEL:-1}" =~ ^[0-9]+$ && "${TRANSFER_PARALLEL:-1}" -ge 1 ]] || fail "TRANSFER_PARALLEL must be a positive integer"
  [[ "${ROW_COUNT_TOLERANCE:-0}" =~ ^[0-9]+$ ]] || fail "ROW_COUNT_TOLERANCE must be a non-negative integer"
  if bool_is_true "${REQUIRE_CHANGE_TICKET}"; then
    [[ -n "${CHANGE_TICKET:-}" ]] || fail "CHANGE_TICKET is required in production mode"
    safe_name "${CHANGE_TICKET}" "CHANGE_TICKET"
  fi
  if ! bool_is_true "${ALLOW_INLINE_PASSWORDS}"; then
    [[ "${SOURCE_CONNECT:-}" != *"/"* || "${SOURCE_CONNECT:-}" == /@* || "${SOURCE_CONNECT:-}" == "/ as "* ]] || fail "Inline source password appears to be present. Use Oracle Wallet/AWX credentials or set ALLOW_INLINE_PASSWORDS=true explicitly."
    [[ "${TARGET_CONNECT:-}" != *"/"* || "${TARGET_CONNECT:-}" == /@* || "${TARGET_CONNECT:-}" == "/ as "* ]] || fail "Inline target password appears to be present. Use Oracle Wallet/AWX credentials or set ALLOW_INLINE_PASSWORDS=true explicitly."
  fi
  if ! bool_is_true "${ALLOW_SYSDBA_CONNECT}"; then
    [[ "${SOURCE_CONNECT:-}" != *"sysdba"* && "${SOURCE_CONNECT:-}" != *"SYSDBA"* ]] || fail "SYSDBA source connection blocked. Use a least-privilege DBA account or set ALLOW_SYSDBA_CONNECT=true explicitly."
    [[ "${TARGET_CONNECT:-}" != *"sysdba"* && "${TARGET_CONNECT:-}" != *"SYSDBA"* ]] || fail "SYSDBA target connection blocked. Use a least-privilege DBA account or set ALLOW_SYSDBA_CONNECT=true explicitly."
  fi
  if ! bool_is_true "${ALLOW_DESTRUCTIVE_IMPORT}"; then
    case "${TABLE_EXISTS_ACTION:-SKIP}" in TRUNCATE|REPLACE) fail "Destructive TABLE_EXISTS_ACTION=${TABLE_EXISTS_ACTION} blocked. Set ALLOW_DESTRUCTIVE_IMPORT=true explicitly." ;; esac
  fi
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

redact() { sed -E 's#(//?)[^/@[:space:]]+:[^/@[:space:]]+@#\1****:****@#g; s#(password=)[^[:space:]]+#\1****#Ig'; }

run_cmd() {
  info "+ $(printf '%q ' "$@" | redact)"
  if bool_is_true "${DRY_RUN:-false}"; then return 0; fi
  "$@"
}

remote_target() {
  if [[ -n "${SSH_USER:-}" ]]; then printf '%s@%s' "${SSH_USER}" "$1"; else printf '%s' "$1"; fi
}

remote_cmd() {
  local host="$1"; shift
  info "+ ssh ${host} <remote command>"
  if bool_is_true "${DRY_RUN:-false}"; then return 0; fi
  ssh ${SSH_OPTS:-} "$(remote_target "${host}")" "$@"
}

set_oracle_env() {
  local home="$1" sid="$2"
  [[ -d "${home}" || "${DRY_RUN:-false}" == "true" ]] || fail "ORACLE_HOME does not exist: ${home}"
  export ORACLE_HOME="${home}"
  export ORACLE_SID="${sid}"
  export PATH="${ORACLE_HOME}/bin:${PATH}"
}

sqlplus_run() {
  local connect="$1" sql_file="$2" output_file="$3"
  shift 3
  [[ -f "${sql_file}" ]] || fail "SQL file not found: ${sql_file}"
  info "Running SQL: ${sql_file} -> ${output_file}"
  if bool_is_true "${DRY_RUN:-false}"; then echo "DRY_RUN SQL ${sql_file}" > "${output_file}"; return 0; fi
  sqlplus -L -s "${connect}" @"${sql_file}" "$@" > "${output_file}"
}

checksum_file() {
  local file="$1" method="${2:-${CHECKSUM_METHOD:-cksum}}"
  case "${method}" in
    cksum) cksum "${file}" ;;
    sum) sum "${file}" ;;
    sha256)
      if command -v openssl >/dev/null 2>&1; then openssl dgst -sha256 "${file}"
      elif command -v sha256sum >/dev/null 2>&1; then sha256sum "${file}"
      else fail "No sha256 checksum command available"; fi ;;
    *) fail "Unsupported checksum method: ${method}" ;;
  esac
}

remote_checksum_cmd() {
  local method="${1:-${CHECKSUM_METHOD:-cksum}}" file="$2"
  case "${method}" in
    cksum|sum) printf '%s %q' "${method}" "${file}" ;;
    sha256) printf 'if command -v openssl >/dev/null 2>&1; then openssl dgst -sha256 %q; elif command -v sha256sum >/dev/null 2>&1; then sha256sum %q; else exit 127; fi' "${file}" "${file}" ;;
  esac
}

write_status() {
  local status="$1"
  printf '%s\n' "${status}" > "${RUN_DIR}/status"
  printf '%s|%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "${status}" >> "${RUN_DIR}/status_history.log"
  info "STATUS=${status}"
}

append_kv() {
  local file="$1" key="$2" value="$3"
  printf '%s=%q\n' "${key}" "${value}" >> "${file}"
}

schema_list_for_datapump() { printf '%s' "${SCHEMAS}" | tr '[:lower:]' '[:upper:]' | sed 's/[[:space:]]//g'; }

acquire_lock() {
  local lock_root="${LOCK_ROOT:-${WORK_ROOT}/locks}"
  mkdir -p "${lock_root}"
  LOCK_DIR="${lock_root}/${MIGRATION_NAME:-migration}_${SOURCE_ORACLE_SID:-src}_${TARGET_ORACLE_SID:-tgt}.lock"
  if ! mkdir "${LOCK_DIR}" 2>/dev/null; then fail "Another pipeline run is active or stale lock exists: ${LOCK_DIR}"; fi
  echo "$$" > "${LOCK_DIR}/pid"
  trap 'release_lock' EXIT INT TERM
}

release_lock() { [[ -n "${LOCK_DIR:-}" && -d "${LOCK_DIR}" ]] && rm -rf "${LOCK_DIR}"; }

stage_done() { [[ -f "${RUN_DIR}/.${1}.done" ]]; }
mark_stage_done() { date '+%Y-%m-%d %H:%M:%S' > "${RUN_DIR}/.${1}.done"; }

require_file_nonempty() { [[ -s "$1" ]] || fail "Required file is missing or empty: $1"; }
