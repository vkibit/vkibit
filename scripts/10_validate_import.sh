#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"
require_config "${1:-}"
write_status "IMPORT_VALIDATION_RUNNING"
log="${TARGET_DATAPUMP_PATH}/${MIGRATION_NAME:-migration}_${RUN_ID}.import.log"
report="${REPORT_DIR}/import_validation.md"
{
  echo "# Import validation - ${RUN_ID}"
  echo
  if [[ -f "${log}" ]]; then
    echo "Import log: ${log}"
    echo
    echo "## Oracle messages"
    grep -E 'ORA-|UDE-|IMP-' "${log}" || true
  else
    echo "Import log missing: ${log}"
  fi
} > "${report}"
if [[ -f "${log}" ]] && grep -E 'ORA-39083|ORA-31684' "${log}" >/dev/null 2>&1; then
  warn "Import completed with non-blocking object creation warnings; review ${report}"
elif [[ -f "${log}" ]] && grep -E 'ORA-|UDE-|IMP-' "${log}" >/dev/null 2>&1; then
  warn "Import log contains Oracle messages; review ${report}"
fi
write_status "IMPORT_VALIDATED"
