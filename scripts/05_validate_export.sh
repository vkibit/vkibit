#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"
require_config "${1:-}"
write_status "EXPORT_VALIDATION_RUNNING"
# shellcheck source=/dev/null
. "${MANIFEST_DIR}/export_manifest.env"
checksums="${MANIFEST_DIR}/export_checksums.txt"
files_list="${MANIFEST_DIR}/export_files.txt"
: > "${checksums}"; : > "${files_list}"
mapfile -t dumps < <(find "${SOURCE_DATAPUMP_PATH}" -type f -name "${DUMP_PATTERN}" -print | sort)
[[ "${#dumps[@]}" -gt 0 ]] || fail "No dump files found in ${SOURCE_DATAPUMP_PATH} matching ${DUMP_PATTERN}"
total=0
for f in "${dumps[@]}"; do
  [[ -s "${f}" ]] || fail "Dump is empty: ${f}"
  size=$(wc -c < "${f}" | tr -d ' ')
  total=$((total + size))
  printf '%s|%s\n' "$(basename "${f}")" "${size}" >> "${files_list}"
  checksum_file "${f}" "${CHECKSUM_METHOD:-cksum}" >> "${checksums}"
done
export_log="${SOURCE_DATAPUMP_PATH}/${EXPORT_LOGFILE}"
if [[ -f "${export_log}" ]]; then
  cp "${export_log}" "${MANIFEST_DIR}/${EXPORT_LOGFILE}"
  if grep -E 'ORA-|UDE-|EXP-' "${export_log}" >/dev/null 2>&1; then
    warn "Export log contains Oracle errors; see ${export_log}"
  fi
else
  warn "Export log not found: ${export_log}"
fi
append_kv "${MANIFEST_DIR}/export_manifest.env" DUMP_COUNT "${#dumps[@]}"
append_kv "${MANIFEST_DIR}/export_manifest.env" TOTAL_SIZE_BYTES "${total}"
append_kv "${MANIFEST_DIR}/export_manifest.env" CHECKSUM_METHOD "${CHECKSUM_METHOD:-cksum}"
write_status "EXPORT_VALIDATED"
