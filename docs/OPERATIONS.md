# Operations guide

## Execution flow

1. Copy `config/migration.env.example` to `config/migration.env`.
2. Update Oracle homes, SIDs, directory names, filesystem paths, schemas, and transfer method.
3. Run `scripts/01_check_prereqs.sh config/migration.env`.
4. Run `./run_pipeline.sh config/migration.env`.
5. Review `reports/<RUN_ID>/final_export_transfer_import_report.md`.

## AIX notes

The scripts use shell utilities commonly present on AIX: `ssh`, `scp`, `sftp`, `cksum`, `sum`, `awk`, `sed`, `find`, `wc`, `diff`, `sqlplus`, `expdp`, and `impdp`. If `rsync` or `openssl` is unavailable, use `TRANSFER_METHOD=scp` and `CHECKSUM_METHOD=cksum`.

## Oracle 11g to 19c notes

For 11g to 19c migrations, validate deprecated features, invalid objects, DBMS_JOB jobs, NLS settings, character sets, and application grants. Prefer importing without legacy statistics and gathering fresh statistics on 19c when the migration window allows it.

## Security

Prefer Oracle Wallet, AWX credentials, or environment-injected secrets. Do not commit passwords. Review generated grants before replaying them on the target.

## End-to-end refresh runbook

For the complete Git, AWX, deployment, execution, validation, rollback, archive, and purge procedure for a PROD to non-PROD refresh, see `docs/RUNBOOK_REFRESH_PROD_TO_NONPROD.md`.
