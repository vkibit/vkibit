#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"
require_config "${1:-}"
write_status "TRANSFER_VALIDATION_RUNNING"
# shellcheck source=/dev/null
. "${MANIFEST_DIR}/export_manifest.env"
target_checksums="${MANIFEST_DIR}/target_checksums.txt"
: > "${target_checksums}"
while IFS='|' read -r file size; do
  target_file="${TARGET_DATAPUMP_PATH}/${file}"
  if [[ "${DRY_RUN:-false}" == "true" || "${TRANSFER_METHOD}" == "shared_fs" ]]; then
    [[ -f "${target_file}" ]] || fail "Transferred file missing: ${target_file}"
    target_size=$(wc -c < "${target_file}" | tr -d ' ')
    if [[ "${target_size}" != "${size}" ]]; then
      fail "Size mismatch for ${file}: source=${size}, target=${target_size}"
    fi
    checksum_file "${target_file}" "${CHECKSUM_METHOD:-cksum}" >> "${target_checksums}"
  else
    target_size=$(ssh ${SSH_OPTS:-} "${SSH_USER:+${SSH_USER}@}${TARGET_HOST}" "wc -c < '${target_file}'" | tr -d ' ')
    if [[ "${target_size}" != "${size}" ]]; then
      fail "Size mismatch for ${file}: source=${size}, target=${target_size}"
    fi
    ssh ${SSH_OPTS:-} "${SSH_USER:+${SSH_USER}@}${TARGET_HOST}" "${CHECKSUM_METHOD:-cksum} '${target_file}'" >> "${target_checksums}"
  fi
done < "${MANIFEST_DIR}/export_files.txt"
# cksum embeds filenames, so normalize to basenames before comparison.
sed 's#.*/##' "${MANIFEST_DIR}/export_checksums.txt" > "${RUN_DIR}/export_checksums.basename.txt"
sed 's#.*/##' "${target_checksums}" > "${RUN_DIR}/target_checksums.basename.txt"
if ! diff -u "${RUN_DIR}/export_checksums.basename.txt" "${RUN_DIR}/target_checksums.basename.txt" > "${REPORT_DIR}/transfer_checksum.diff"; then
  fail "Checksum mismatch after transfer; see ${REPORT_DIR}/transfer_checksum.diff"
fi
write_status "TRANSFER_VALIDATED"
