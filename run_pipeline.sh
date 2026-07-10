#!/usr/bin/env bash
set -euo pipefail

CFG="${1:-config/migration.env}"
ROOT="$(cd "$(dirname "$0")" && pwd)"
. "${ROOT}/scripts/lib/common.sh"
require_config "${CFG}"
acquire_lock
write_status "PIPELINE_STARTED"

steps=(
  "01_check_prereqs.sh"
  "02_collect_source_inventory.sh"
  "03_prepare_export.sh"
  "04_run_export.sh"
  "05_validate_export.sh"
  "06_transfer_dumps.sh"
  "07_validate_transfer.sh"
  "08_prepare_target.sh"
  "09_run_import.sh"
  "10_validate_import.sh"
  "11_collect_target_inventory.sh"
  "12_compare_inventories.sh"
  "13_generate_final_report.sh"
)

for step in "${steps[@]}"; do
  echo "========== ${step} =========="
  "${ROOT}/scripts/${step}" "${CFG}"
done
write_status "PIPELINE_FINISHED"
