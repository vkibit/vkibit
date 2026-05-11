#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/lib/common.sh"
require_config "${1:-}"
write_status "TRANSFER_RUNNING"
# shellcheck source=/dev/null
. "${MANIFEST_DIR}/export_manifest.env"
transfer_log="${LOG_DIR}/transfer_${RUN_ID}.log"
if [[ "${DRY_RUN:-false}" == "true" || "${TRANSFER_METHOD}" == "shared_fs" ]]; then
  mkdir -p "${TARGET_DATAPUMP_PATH}"
else
  remote_cmd "${TARGET_HOST}" "mkdir -p '${TARGET_DATAPUMP_PATH}'"
fi
transfer_one() {
  local src="$1" dst_dir="$2"
  if [[ "${DRY_RUN:-false}" == "true" ]]; then
    cp "${src}" "${dst_dir}/" >> "${transfer_log}" 2>&1
    return 0
  fi
  case "${TRANSFER_METHOD}" in
    scp)
      local user_prefix=""; [[ -n "${SSH_USER:-}" ]] && user_prefix="${SSH_USER}@"
      run_shell "scp ${SSH_OPTS:-} '${src}' '${user_prefix}${TARGET_HOST}:${dst_dir}/'" >> "${transfer_log}" 2>&1
      ;;
    sftp)
      local user_prefix=""; [[ -n "${SSH_USER:-}" ]] && user_prefix="${SSH_USER}@"
      if [[ "${DRY_RUN:-false}" == "true" ]]; then info "DRY_RUN sftp ${src}"; else printf 'put %s %s/\n' "${src}" "${dst_dir}" | sftp ${SSH_OPTS:-} "${user_prefix}${TARGET_HOST}" >> "${transfer_log}" 2>&1; fi
      ;;
    rsync)
      local user_prefix=""; [[ -n "${SSH_USER:-}" ]] && user_prefix="${SSH_USER}@"
      run_shell "rsync -av --partial -e 'ssh ${SSH_OPTS:-}' '${src}' '${user_prefix}${TARGET_HOST}:${dst_dir}/'" >> "${transfer_log}" 2>&1
      ;;
    shared_fs)
      run_cmd cp "${src}" "${dst_dir}/" >> "${transfer_log}" 2>&1
      ;;
    *) fail "Unsupported transfer method: ${TRANSFER_METHOD}" ;;
  esac
}
while IFS='|' read -r file _size; do
  transfer_one "${SOURCE_DATAPUMP_PATH}/${file}" "${TARGET_DATAPUMP_PATH}"
done < "${MANIFEST_DIR}/export_files.txt"
for meta in "${MANIFEST_DIR}/export_manifest.env" "${MANIFEST_DIR}/export_checksums.txt" "${MANIFEST_DIR}/export_files.txt" "${RUN_DIR}/source_inventory.lst"; do
  [[ -f "${meta}" ]] && transfer_one "${meta}" "${TARGET_DATAPUMP_PATH}"
done
write_status "TRANSFER_DONE"
