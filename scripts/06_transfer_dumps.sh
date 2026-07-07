#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"
require_config "${1:-}"
write_status "TRANSFER_RUNNING"
# shellcheck source=/dev/null
. "${MANIFEST_DIR}/export_manifest.env"
transfer_log="${LOG_DIR}/transfer_${RUN_ID}.log"
if bool_is_true "${DRY_RUN:-false}" || [[ "${TRANSFER_METHOD}" == "shared_fs" ]]; then
  mkdir -p "${TARGET_DATAPUMP_PATH}"
else
  remote_cmd "${TARGET_HOST}" mkdir -p "${TARGET_DATAPUMP_PATH}"
fi
transfer_one() {
  local src="$1" dst_dir="$2" base
  base="$(basename "${src}")"
  require_file_nonempty "${src}"
  if bool_is_true "${DRY_RUN:-false}"; then
    cp -p "${src}" "${dst_dir}/" >> "${transfer_log}" 2>&1
    return 0
  fi
  case "${TRANSFER_METHOD}" in
    scp)
      scp ${SSH_OPTS:-} -p "${src}" "$(remote_target "${TARGET_HOST}"):${dst_dir}/${base}" >> "${transfer_log}" 2>&1
      ;;
    sftp)
      printf 'put %s %s/%s\n' "${src}" "${dst_dir}" "${base}" | sftp ${SSH_OPTS:-} "$(remote_target "${TARGET_HOST}")" >> "${transfer_log}" 2>&1
      ;;
    rsync)
      rsync -av --partial -e "ssh ${SSH_OPTS:-}" "${src}" "$(remote_target "${TARGET_HOST}"):${dst_dir}/${base}" >> "${transfer_log}" 2>&1
      ;;
    shared_fs)
      cp -p "${src}" "${dst_dir}/" >> "${transfer_log}" 2>&1
      ;;
    *) fail "Unsupported transfer method: ${TRANSFER_METHOD}" ;;
  esac
}
while IFS='|' read -r file _size; do
  transfer_one "${SOURCE_DATAPUMP_PATH}/${file}" "${TARGET_DATAPUMP_PATH}"
done < "${MANIFEST_DIR}/export_files.txt"
for meta in "${MANIFEST_DIR}/export_manifest.env" "${MANIFEST_DIR}/export_checksums.txt" "${MANIFEST_DIR}/export_files.txt" "${MANIFEST_DIR}/${EXPORT_LOGFILE}" "${RUN_DIR}/source_inventory.lst"; do
  [[ -f "${meta}" ]] && transfer_one "${meta}" "${TARGET_DATAPUMP_PATH}"
done
write_status "TRANSFER_DONE"
mark_stage_done "06_transfer"
