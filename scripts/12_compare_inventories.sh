#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"
require_config "${1:-}"
write_status "COMPARISON_RUNNING"
source="${RUN_DIR}/source_inventory.lst"
target="${RUN_DIR}/target_inventory.lst"
report="${REPORT_DIR}/comparison_report.md"
{
  echo "# Source / target comparison - ${RUN_ID}"
  echo
  if [[ ! -f "${source}" || ! -f "${target}" ]]; then
    echo "Inventory files are missing; comparison cannot be completed."
    exit 0
  fi
  echo "## Object count differences"
  echo
  echo '```diff'
  diff -u <(grep '^OBJECT_COUNT|' "${source}" | sort) <(grep '^OBJECT_COUNT|' "${target}" | sort) || true
  echo '```'
  echo
  echo "## Row count differences"
  echo
  echo '```diff'
  diff -u <(grep -E '^(ROW_COUNT|ROW_COUNT_REAL|MV_ROW_COUNT)\|' "${source}" | sort) <(grep -E '^(ROW_COUNT|ROW_COUNT_REAL|MV_ROW_COUNT)\|' "${target}" | sort) || true
  echo '```'
  echo
  echo "## Roles and privileges differences"
  echo
  echo '```diff'
  diff -u <(grep -E '^(ROLE_GRANT|SYS_PRIV|TAB_PRIV)\|' "${source}" | sort) <(grep -E '^(ROLE_GRANT|SYS_PRIV|TAB_PRIV)\|' "${target}" | sort) || true
  echo '```'
  echo
  echo "## Invalid objects differences"
  echo
  echo '```diff'
  diff -u <(grep '^INVALID_OBJECT|' "${source}" | sort) <(grep '^INVALID_OBJECT|' "${target}" | sort) || true
  echo '```'
} > "${report}"
write_status "COMPARISON_DONE"
