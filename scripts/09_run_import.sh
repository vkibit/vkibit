#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"
require_config "${1:-}"
write_status "IMPORT_RUNNING"
set_oracle_env "${TARGET_ORACLE_HOME}" "${TARGET_ORACLE_SID}"
# shellcheck source=/dev/null
. "${MANIFEST_DIR}/export_manifest.env"
par="${RUN_DIR}/impdp_${RUN_ID}.par"
{
  echo "DIRECTORY=${TARGET_DATAPUMP_DIR_NAME}"
  echo "DUMPFILE=${DUMP_PATTERN}"
  echo "LOGFILE=${MIGRATION_NAME:-migration}_${RUN_ID}.import.log"
  echo "SCHEMAS=$(schema_list_for_datapump)"
  echo "PARALLEL=${IMPORT_PARALLEL:-1}"
  echo "TABLE_EXISTS_ACTION=${TABLE_EXISTS_ACTION:-SKIP}"
  echo "METRICS=Y"
  echo "LOGTIME=ALL"
  [[ -n "${REMAP_SCHEMA:-}" ]] && printf '%s' "${REMAP_SCHEMA}" | tr ',' '\n' | sed 's/^/REMAP_SCHEMA=/'
  [[ -n "${REMAP_TABLESPACE:-}" ]] && printf '%s' "${REMAP_TABLESPACE}" | tr ',' '\n' | sed 's/^/REMAP_TABLESPACE=/'
  [[ -n "${TRANSFORM_SEGMENT_ATTRIBUTES:-}" ]] && echo "TRANSFORM=SEGMENT_ATTRIBUTES:${TRANSFORM_SEGMENT_ATTRIBUTES}"
} > "${par}"
if [[ "${DRY_RUN:-false}" == "true" ]]; then
  echo "Job successfully completed" > "${TARGET_DATAPUMP_PATH}/${MIGRATION_NAME:-migration}_${RUN_ID}.import.log"
else
  impdp "${TARGET_CONNECT}" parfile="${par}" | tee "${LOG_DIR}/impdp_${RUN_ID}.console.log"
fi
cp "${par}" "${MANIFEST_DIR}/$(basename "${par}")"
write_status "IMPORT_DONE"
