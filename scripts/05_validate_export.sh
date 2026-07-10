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
total=0; count=0
while IFS= read -r f; do
  [[ -s "${f}" ]] || fail "Dump is empty: ${f}"
  size=$(wc -c < "${f}" | tr -d ' ')
  total=$((total + size)); count=$((count + 1))
  printf '%s|%s\n' "$(basename "${f}")" "${size}" >> "${files_list}"
  checksum_file "${f}" "${CHECKSUM_METHOD:-cksum}" >> "${checksums}"
done < <(find "${SOURCE_DATAPUMP_PATH}" -type f -name "${DUMP_PATTERN}" -print | sort)
[[ "${count}" -gt 0 ]] || fail "No dump files found in ${SOURCE_DATAPUMP_PATH} matching ${DUMP_PATTERN}"
export_log="${SOURCE_DATAPUMP_PATH}/${EXPORT_LOGFILE}"
require_file_nonempty "${export_log}"
cp "${export_log}" "${MANIFEST_DIR}/${EXPORT_LOGFILE}"
if grep -E 'ORA-|UDE-|EXP-' "${export_log}" >/dev/null 2>&1; then
  if grep -E 'successfully completed|termin(e|é) avec succ' "${export_log}" >/dev/null 2>&1; then warn "Export log contains Oracle messages; review ${export_log}"; else fail "Export log contains Oracle errors without success marker: ${export_log}"; fi
fi
append_kv "${MANIFEST_DIR}/export_manifest.env" DUMP_COUNT "${count}"
append_kv "${MANIFEST_DIR}/export_manifest.env" TOTAL_SIZE_BYTES "${total}"
append_kv "${MANIFEST_DIR}/export_manifest.env" CHECKSUM_METHOD "${CHECKSUM_METHOD:-cksum}"
write_status "EXPORT_VALIDATED"
mark_stage_done "05_validate_export"
