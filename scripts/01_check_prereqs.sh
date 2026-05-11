#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"
require_config "${1:-}"
require_vars SOURCE_HOST TARGET_HOST SOURCE_ORACLE_HOME SOURCE_ORACLE_SID SOURCE_CONNECT TARGET_ORACLE_HOME TARGET_ORACLE_SID TARGET_CONNECT SOURCE_DATAPUMP_DIR_NAME SOURCE_DATAPUMP_PATH TARGET_DATAPUMP_DIR_NAME TARGET_DATAPUMP_PATH SCHEMAS TRANSFER_METHOD
write_status "PRECHECK_RUNNING"
report="${REPORT_DIR}/01_precheck.md"
{
  echo "# Precheck report - ${RUN_ID}"
  echo
  echo "| Check | Result | Detail |"
  echo "|---|---:|---|"
} > "${report}"
check_local_cmd() {
  local cmd="$1"
  if command -v "${cmd}" >/dev/null 2>&1; then
    echo "| local command ${cmd} | OK | $(command -v "${cmd}") |" >> "${report}"
  else
    echo "| local command ${cmd} | WARN | missing on controller |" >> "${report}"
    [[ "${STOP_ON_WARNING:-false}" == "true" ]] && fail "Missing command ${cmd}"
  fi
}
for c in ssh awk sed date wc find sort; do check_local_cmd "${c}"; done
case "${TRANSFER_METHOD}" in scp) check_local_cmd scp ;; sftp) check_local_cmd sftp ;; rsync) check_local_cmd rsync ;; shared_fs) ;; *) fail "Invalid TRANSFER_METHOD=${TRANSFER_METHOD}" ;; esac
case "${ROW_COUNT_MODE:-FAST}" in FAST|BALANCED|FULL) ;; *) fail "Invalid ROW_COUNT_MODE=${ROW_COUNT_MODE}" ;; esac
case "${CHECKSUM_METHOD:-cksum}" in cksum|sum|sha256) ;; *) fail "Invalid CHECKSUM_METHOD=${CHECKSUM_METHOD}" ;; esac
{
  echo "| schemas | OK | ${SCHEMAS} |"
  echo "| transfer method | OK | ${TRANSFER_METHOD} |"
  echo "| row count mode | OK | ${ROW_COUNT_MODE:-FAST} |"
  echo "| dry run | INFO | ${DRY_RUN:-false} |"
} >> "${report}"
write_status "PRECHECK_DONE"
