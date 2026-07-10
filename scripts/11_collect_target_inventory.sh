#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"
require_config "${1:-}"
write_status "TARGET_INVENTORY_RUNNING"
set_oracle_env "${TARGET_ORACLE_HOME}" "${TARGET_ORACLE_SID}"
export PIPELINE_SCHEMAS="$(schema_list_for_datapump)"
export PIPELINE_ROW_COUNT_MODE="${ROW_COUNT_MODE:-FAST}"
export PIPELINE_CRITICAL_TABLES="${CRITICAL_TABLES:-}"
sqlplus_run "${TARGET_CONNECT}" "${REPO_ROOT}/sql/collect_inventory.sql" "${RUN_DIR}/target_inventory.lst" "${PIPELINE_SCHEMAS}" "${PIPELINE_ROW_COUNT_MODE}" "${PIPELINE_CRITICAL_TABLES}"
cp "${RUN_DIR}/target_inventory.lst" "${REPORT_DIR}/target_inventory.lst"
write_status "TARGET_INVENTORY_DONE"
