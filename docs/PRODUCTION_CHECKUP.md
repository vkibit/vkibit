# Production hardening checkup

This checklist records the controls expected before running the Oracle export / transfer / import pipeline in an ultra-critical production environment.

## Robustness controls

- Run with `STRICT_MODE=true` and a valid `CHANGE_TICKET`.
- Keep `ALLOW_SYSDBA_CONNECT=false` and use a least-privilege Data Pump administration account with explicit grants.
- Keep `ALLOW_DESTRUCTIVE_IMPORT=false` unless a signed change explicitly authorizes `TRUNCATE` or `REPLACE`.
- Use a unique `RUN_ID` for every production run; artifact overwrite is blocked unless `ALLOW_OVERWRITE_ARTIFACTS=true` is explicitly set.
- Review `reports/<RUN_ID>/01_precheck.md` before export.
- Keep source and target Data Pump directories on filesystems sized for the dump volume plus operational margin.
- Use `FLASHBACK_TIME=SYSTIMESTAMP` when source consistency is required while applications remain online.

## Transfer integrity controls

- Prefer `CHECKSUM_METHOD=sha256` when `openssl` or `sha256sum` is available on AIX.
- Use `rsync` for large dumps when validated by security because it supports partial transfer recovery.
- The pipeline validates source dump size, source checksum, target size, target checksum, and aggregate checksum diff before import.
- Do not bypass `07_validate_transfer.sh`; import must only start after `TRANSFER_VALIDATED`.

## Security controls

- Inject secrets through AWX credentials, Oracle Wallet, or environment-level secret management; never commit passwords. Inline passwords are blocked unless `ALLOW_INLINE_PASSWORDS=true` is explicitly set under a break-glass procedure.
- Restrict artifact permissions with `umask 077` and store logs/manifests in protected paths.
- Review generated target SQL and grants before applying them.
- Avoid `COMPRESSION=ALL` unless licensing has been validated.
- Archive reports and manifests in the enterprise evidence store associated with `CHANGE_TICKET`.

## Idempotence and recovery

- Each run is isolated by `RUN_ID` under `work/`, `logs/`, `reports/`, and `manifests/`.
- A lock prevents concurrent runs for the same migration/source/target pair.
- If a transfer checksum fails, investigate and rerun the transfer/validation stages using the same immutable export artifacts.
- If import fails, preserve the import log, comparison reports, and Data Pump parfiles before any retry.

## Performance tuning

- Set `EXPORT_PARALLEL` and `IMPORT_PARALLEL` according to CPU, I/O bandwidth, dump filesystem throughput, and target redo/undo capacity.
- Use multiple dump files through `%U`, already configured by the export parfile generator.
- Use `ROW_COUNT_MODE=FAST` for large estates, `BALANCED` for selected critical tables, and `FULL` only when the migration window allows real counts.
- Exclude statistics during export when target-side statistics will be gathered after import.

## Go / no-go gates

A production run should not proceed unless all of the following are true:

1. Change ticket approved.
2. Precheck report reviewed.
3. Source inventory generated.
4. Export log contains a success marker.
5. Dump manifest and checksums generated.
6. Transfer checksum validation passed.
7. Target preparation report reviewed.
8. Import log contains a success marker.
9. Target inventory generated.
10. Comparison report reviewed and signed off.
