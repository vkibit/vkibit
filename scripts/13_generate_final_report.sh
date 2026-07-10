#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"
require_config "${1:-}"
write_status "REPORT_RUNNING"
final="${REPORT_DIR}/final_export_transfer_import_report.md"
status="SUCCESS"
if [[ -f "${REPORT_DIR}/comparison_report.md" ]] && grep -E '^[-+](OBJECT_COUNT|ROW_COUNT|ROW_COUNT_REAL|MV_ROW_COUNT|ROLE_GRANT|SYS_PRIV|TAB_PRIV|INVALID_OBJECT)\|' "${REPORT_DIR}/comparison_report.md" >/dev/null 2>&1; then
  status="SUCCESS_WITH_WARNINGS"
fi
{
  echo "# Final Oracle Export / Transfer / Import report"
  echo
  echo "| Field | Value |"
  echo "|---|---|"
  echo "| Run ID | ${RUN_ID} |"
  echo "| Migration | ${MIGRATION_NAME:-migration} |"
  echo "| Source host | ${SOURCE_HOST} |"
  echo "| Source SID | ${SOURCE_ORACLE_SID} |"
  echo "| Target host | ${TARGET_HOST} |"
  echo "| Target SID | ${TARGET_ORACLE_SID} |"
  echo "| Schemas | $(schema_list_for_datapump) |"
  echo "| Transfer method | ${TRANSFER_METHOD} |"
  echo "| Checksum method | ${CHECKSUM_METHOD:-cksum} |"
  echo "| Export parallel | ${EXPORT_PARALLEL:-1} |"
  echo "| Import parallel | ${IMPORT_PARALLEL:-1} |"
  echo "| Final status | ${status} |"
  echo
  echo "## Artifacts"
  echo
  echo "- Precheck: ${REPORT_DIR}/01_precheck.md"
  echo "- Source inventory: ${REPORT_DIR}/source_inventory.lst"
  echo "- Export manifest: ${MANIFEST_DIR}/export_manifest.env"
  echo "- Export checksums: ${MANIFEST_DIR}/export_checksums.txt"
  echo "- Target checksums: ${MANIFEST_DIR}/target_checksums.txt"
  echo "- Import validation: ${REPORT_DIR}/import_validation.md"
  echo "- Target inventory: ${REPORT_DIR}/target_inventory.lst"
  echo "- Comparison: ${REPORT_DIR}/comparison_report.md"
  echo
  echo "## Operational verdict"
  echo
  if [[ "${status}" == "SUCCESS" ]]; then
    echo "Export, transfer checksum validation, import validation, and inventory comparison completed without detected differences."
  else
    echo "The technical chain completed, but comparison differences or warnings require DBA/application review."
  fi
} > "${final}"
write_status "${status}"
echo "${final}"
