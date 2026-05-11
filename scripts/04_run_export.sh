#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"
require_config "${1:-}"
write_status "EXPORT_RUNNING"
set_oracle_env "${SOURCE_ORACLE_HOME}" "${SOURCE_ORACLE_SID}"
par="${RUN_DIR}/expdp_${RUN_ID}.par"
[[ -f "${par}" ]] || fail "Export parfile missing: ${par}"
if [[ "${DRY_RUN:-false}" == "true" ]]; then
  mkdir -p "${SOURCE_DATAPUMP_PATH}"
  echo "dry-run dump" > "${SOURCE_DATAPUMP_PATH}/${MIGRATION_NAME:-migration}_${RUN_ID}_01.dmp"
  echo "Job successfully completed" > "${SOURCE_DATAPUMP_PATH}/${MIGRATION_NAME:-migration}_${RUN_ID}.export.log"
else
  expdp "${SOURCE_CONNECT}" parfile="${par}" | tee "${LOG_DIR}/expdp_${RUN_ID}.console.log"
fi
cp "${par}" "${MANIFEST_DIR}/$(basename "${par}")"
write_status "EXPORT_DONE"
