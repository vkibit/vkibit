#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"
require_config "${1:-}"
write_status "TARGET_PREP_RUNNING"
set_oracle_env "${TARGET_ORACLE_HOME}" "${TARGET_ORACLE_SID}"
export PIPELINE_SCHEMAS="$(schema_list_for_datapump)"
export PIPELINE_TARGET_DIR_NAME="${TARGET_DATAPUMP_DIR_NAME}"
export PIPELINE_TARGET_DIR_PATH="${TARGET_DATAPUMP_PATH}"
sqlplus_run "${TARGET_CONNECT}" "${REPO_ROOT}/sql/prepare_target.sql" "${REPORT_DIR}/target_prepare.lst" "${PIPELINE_SCHEMAS}" "${PIPELINE_TARGET_DIR_NAME}" "${PIPELINE_TARGET_DIR_PATH}"
write_status "TARGET_PREPARED"
