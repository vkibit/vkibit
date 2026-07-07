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
    awk '/ORA-|UDE-|IMP-/{print}' "${log}" || true
  else
    echo "Import log missing: ${log}"
  fi
} > "${report}"
require_file_nonempty "${log}"
if ! grep -E 'successfully completed|termin(e|é) avec succ' "${log}" >/dev/null 2>&1; then
  fail "Import log does not contain a success marker: ${log}"
fi
if grep -E 'ORA-|UDE-|IMP-' "${log}" >/dev/null 2>&1; then
  warn "Import log contains Oracle messages; review ${report}"
fi
write_status "IMPORT_VALIDATED"
mark_stage_done "10_validate_import"
