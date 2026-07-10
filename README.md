# Oracle Export / Transfer / Import Automation Pipeline

This repository implements an end-to-end Oracle Data Pump pipeline for AIX 7 environments and Oracle 11g/19c migrations.

The pipeline automates:

1. Source and target prechecks.
2. Source schema inventory collection.
3. Oracle Data Pump export preparation.
4. `expdp` execution.
5. Post-export dump validation.
6. Dump, log, manifest, and inventory transfer from source to target.
7. Post-transfer size and checksum validation.
8. Target alignment recommendations.
9. `impdp` execution.
10. Post-import validation.
11. Target schema inventory collection.
12. Source/target comparison.
13. Final Export / Transfer / Import report generation.

## Supported context

- AIX 7 execution hosts.
- Oracle 11g and Oracle 19c.
- Schema-level Data Pump migrations.
- GitLab-based versioning.
- Ansible/AWX orchestration.
- Transfer by `scp`, `sftp`, `rsync`, or shared filesystem.
- Production guardrails: strict configuration validation, change ticket enforcement, least-privilege connection defaults, artifact overwrite protection, private artifact permissions, and per-migration locking.

## Repository layout

```text
config/                  Example configuration
scripts/                 Pipeline shell steps
scripts/lib/common.sh    Shared shell functions
sql/                     Oracle SQL inventory and target prep scripts
ansible/                 AWX/Ansible playbooks and templates
docs/                    Operations and AWX guidance
reports/                 Generated reports, grouped by RUN_ID
logs/                    Runtime logs, grouped by RUN_ID
manifests/               Dump manifests and checksums, grouped by RUN_ID
work/                    Runtime working files, grouped by RUN_ID
```

## Quick start

```bash
cp config/migration.env.example config/migration.env
vi config/migration.env
./scripts/01_check_prereqs.sh config/migration.env
./run_pipeline.sh config/migration.env
```

For a non-invasive local simulation, set `DRY_RUN="true"` in `config/migration.env`.

## Key configuration variables

| Variable | Purpose |
|---|---|
| `SOURCE_ORACLE_HOME`, `SOURCE_ORACLE_SID`, `SOURCE_CONNECT` | Source Oracle connection context |
| `TARGET_ORACLE_HOME`, `TARGET_ORACLE_SID`, `TARGET_CONNECT` | Target Oracle connection context |
| `SCHEMAS` | Comma-separated schema list to export/import |
| `SOURCE_DATAPUMP_DIR_NAME`, `SOURCE_DATAPUMP_PATH` | Source Oracle directory object and filesystem path |
| `TARGET_DATAPUMP_DIR_NAME`, `TARGET_DATAPUMP_PATH` | Target Oracle directory object and filesystem path |
| `TRANSFER_METHOD` | `scp`, `sftp`, `rsync`, or `shared_fs` |
| `CHECKSUM_METHOD` | `cksum`, `sum`, or `sha256` |
| `ROW_COUNT_MODE` | `FAST`, `BALANCED`, or `FULL` inventory strategy |
| `REMAP_SCHEMA`, `REMAP_TABLESPACE` | Optional Data Pump remapping |
| `EXPORT_PARALLEL`, `IMPORT_PARALLEL` | Data Pump parallelism |

## Transfer validation

The transfer stage creates a source-side manifest and checksum file, transfers all dump files and metadata, then validates target-side file presence, byte size, and checksum equality. This makes dump transfer a first-class controlled stage between export and import.

## Reports

The final report is generated at:

```text
reports/<RUN_ID>/final_export_transfer_import_report.md
```

Supporting reports and artifacts include:

- precheck report;
- source inventory;
- export manifest;
- source and target checksums;
- import validation report;
- target inventory;
- source/target comparison report.

## AWX usage

Use `ansible/playbooks/oracle_expimp_pipeline.yml` as the AWX job template entry point. Generate `config/migration.env` from `ansible/templates/migration.env.j2` using AWX survey variables and credentials.

See `docs/AWX_SURVEY.md`, `docs/OPERATIONS.md`, `docs/PRODUCTION_CHECKUP.md`, and `docs/RUNBOOK_REFRESH_PROD_TO_NONPROD.md` for operational, deployment, AWX, and production go/no-go details.

## Safety notes

- Do not commit passwords or clear-text secrets.
- Keep `STRICT_MODE=true`, provide `CHANGE_TICKET`, and avoid SYSDBA connections unless a break-glass procedure explicitly sets `ALLOW_SYSDBA_CONNECT=true`.
- Review generated target preparation recommendations before applying privileged changes.
- For Oracle 11g to 19c migrations, validate invalid objects, deprecated features, NLS/charset compatibility, scheduler jobs, and application grants.
- `COMPRESSION=ALL` may require Oracle Advanced Compression licensing; use `METADATA_ONLY` unless your licensing permits data compression.
