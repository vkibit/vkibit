#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"
require_config "${1:-}"
write_status "SOURCE_INVENTORY_RUNNING"
set_oracle_env "${SOURCE_ORACLE_HOME}" "${SOURCE_ORACLE_SID}"
export PIPELINE_SCHEMAS="$(schema_list_for_datapump)"
export PIPELINE_ROW_COUNT_MODE="${ROW_COUNT_MODE:-FAST}"
export PIPELINE_CRITICAL_TABLES="${CRITICAL_TABLES:-}"
sqlplus_run "${SOURCE_CONNECT}" "${REPO_ROOT}/sql/collect_inventory.sql" "${RUN_DIR}/source_inventory.lst" "${PIPELINE_SCHEMAS}" "${PIPELINE_ROW_COUNT_MODE}" "${PIPELINE_CRITICAL_TABLES}"
cp "${RUN_DIR}/source_inventory.lst" "${REPORT_DIR}/source_inventory.lst"
write_status "SOURCE_INVENTORY_DONE"
