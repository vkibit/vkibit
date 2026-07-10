#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"
require_config "${1:-}"
require_vars SOURCE_HOST TARGET_HOST SOURCE_ORACLE_HOME SOURCE_ORACLE_SID SOURCE_CONNECT TARGET_ORACLE_HOME TARGET_ORACLE_SID TARGET_CONNECT SOURCE_DATAPUMP_DIR_NAME SOURCE_DATAPUMP_PATH TARGET_DATAPUMP_DIR_NAME TARGET_DATAPUMP_PATH SCHEMAS TRANSFER_METHOD CHANGE_TICKET
write_status "PRECHECK_RUNNING"
report="${REPORT_DIR}/01_precheck.md"
{
  echo "# Production precheck report - ${RUN_ID}"
  echo
  echo "| Check | Result | Detail |"
  echo "|---|---:|---|"
} > "${report}"
check_local_cmd() {
  local cmd="$1"
  if command -v "${cmd}" >/dev/null 2>&1; then
    echo "| local command ${cmd} | OK | $(command -v "${cmd}") |" >> "${report}"
  else
    echo "| local command ${cmd} | BLOCKING | missing on controller |" >> "${report}"
    fail "Missing command ${cmd}"
  fi
}
check_optional_cmd() {
  local cmd="$1"
  if command -v "${cmd}" >/dev/null 2>&1; then echo "| optional command ${cmd} | OK | $(command -v "${cmd}") |" >> "${report}"
  else echo "| optional command ${cmd} | WARN | missing |" >> "${report}"; fi
}
for c in awk sed date wc find sort diff ssh; do check_local_cmd "${c}"; done
case "${TRANSFER_METHOD}" in scp) check_local_cmd scp ;; sftp) check_local_cmd sftp ;; rsync) check_local_cmd rsync ;; shared_fs) check_local_cmd cp ;; esac
case "${CHECKSUM_METHOD}" in sha256) check_optional_cmd openssl; check_optional_cmd sha256sum ;; cksum) check_local_cmd cksum ;; sum) check_local_cmd sum ;; esac
if ! bool_is_true "${DRY_RUN:-false}"; then
  [[ -x "${SOURCE_ORACLE_HOME}/bin/sqlplus" ]] || fail "sqlplus missing under SOURCE_ORACLE_HOME"
  [[ -x "${SOURCE_ORACLE_HOME}/bin/expdp" ]] || fail "expdp missing under SOURCE_ORACLE_HOME"
  [[ -x "${TARGET_ORACLE_HOME}/bin/sqlplus" ]] || fail "sqlplus missing under TARGET_ORACLE_HOME"
  [[ -x "${TARGET_ORACLE_HOME}/bin/impdp" ]] || fail "impdp missing under TARGET_ORACLE_HOME"
fi
mkdir -p "${SOURCE_DATAPUMP_PATH}" "${TARGET_DATAPUMP_PATH}" 2>/dev/null || true
src_free=$(df -Pk "${SOURCE_DATAPUMP_PATH}" 2>/dev/null | awk 'NR==2 {print $4}' || echo UNKNOWN)
tgt_free=$(df -Pk "${TARGET_DATAPUMP_PATH}" 2>/dev/null | awk 'NR==2 {print $4}' || echo UNKNOWN)
{
  echo "| change ticket | OK | ${CHANGE_TICKET} |"
  echo "| schemas | OK | $(schema_list_for_datapump) |"
  echo "| transfer method | OK | ${TRANSFER_METHOD} |"
  echo "| checksum method | OK | ${CHECKSUM_METHOD:-cksum} |"
  echo "| row count mode | OK | ${ROW_COUNT_MODE:-FAST} |"
  echo "| source dump filesystem free KB | INFO | ${src_free} |"
  echo "| target dump filesystem free KB | INFO | ${tgt_free} |"
  echo "| destructive import allowed | INFO | ${ALLOW_DESTRUCTIVE_IMPORT:-false} |"
  echo "| sysdba connect allowed | INFO | ${ALLOW_SYSDBA_CONNECT:-false} |"
  echo "| dry run | INFO | ${DRY_RUN:-false} |"
} >> "${report}"
write_status "PRECHECK_DONE"
mark_stage_done "01_precheck"
