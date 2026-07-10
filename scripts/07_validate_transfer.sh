#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"
require_config "${1:-}"
write_status "TRANSFER_VALIDATION_RUNNING"
# shellcheck source=/dev/null
. "${MANIFEST_DIR}/export_manifest.env"
target_checksums="${MANIFEST_DIR}/target_checksums.txt"
validation_report="${REPORT_DIR}/transfer_validation.md"
: > "${target_checksums}"
{
  echo "# Transfer validation - ${RUN_ID}"
  echo
  echo "| File | Size check | Checksum source/target |"
  echo "|---|---:|---|"
} > "${validation_report}"
while IFS='|' read -r file size; do
  target_file="${TARGET_DATAPUMP_PATH}/${file}"
  if bool_is_true "${DRY_RUN:-false}" || [[ "${TRANSFER_METHOD}" == "shared_fs" ]]; then
    [[ -f "${target_file}" ]] || fail "Transferred file missing: ${target_file}"
    target_size=$(wc -c < "${target_file}" | tr -d ' ')
    [[ "${target_size}" == "${size}" ]] || fail "Size mismatch for ${file}: source=${size}, target=${target_size}"
    checksum_file "${target_file}" "${CHECKSUM_METHOD:-cksum}" >> "${target_checksums}"
  else
    target_size=$(ssh ${SSH_OPTS:-} "$(remote_target "${TARGET_HOST}")" "wc -c < \"${target_file}\"" | tr -d ' ')
    [[ "${target_size}" == "${size}" ]] || fail "Size mismatch for ${file}: source=${size}, target=${target_size}"
    ssh ${SSH_OPTS:-} "$(remote_target "${TARGET_HOST}")" "$(remote_checksum_cmd "${CHECKSUM_METHOD:-cksum}" "${target_file}")" >> "${target_checksums}"
  fi
  echo "| ${file} | OK (${size} bytes) | pending aggregate diff |" >> "${validation_report}"
done < "${MANIFEST_DIR}/export_files.txt"
sed 's#.*/##' "${MANIFEST_DIR}/export_checksums.txt" > "${RUN_DIR}/export_checksums.basename.txt"
sed 's#.*/##' "${target_checksums}" > "${RUN_DIR}/target_checksums.basename.txt"
if ! diff -u "${RUN_DIR}/export_checksums.basename.txt" "${RUN_DIR}/target_checksums.basename.txt" > "${REPORT_DIR}/transfer_checksum.diff"; then
  if bool_is_true "${RETRANSFER_ON_CHECKSUM_FAILURE:-false}"; then
    warn "Checksum mismatch after transfer; retransmission is configured but automatic selective retry is intentionally disabled in strict production mode. Rerun transfer after investigation."
  fi
  fail "Checksum mismatch after transfer; see ${REPORT_DIR}/transfer_checksum.diff"
fi
echo "\nChecksum comparison: OK" >> "${validation_report}"
write_status "TRANSFER_VALIDATED"
mark_stage_done "07_validate_transfer"
