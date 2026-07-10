# AWX survey proposal

Recommended AWX survey fields for controlled execution:

| Field | Type | Example | Required |
|---|---|---|---|
| source_host | text | aix-src-01 | yes |
| target_host | text | aix-tgt-01 | yes |
| source_oracle_sid | text | SRC11G | yes |
| target_oracle_sid | text | TGT19C | yes |
| schemas | text | APP,REF,FIN | yes |
| row_count_mode | multiple choice | FAST/BALANCED/FULL | yes |
| transfer_method | multiple choice | scp/sftp/rsync/shared_fs | yes |
| export_parallel | integer | 4 | yes |
| import_parallel | integer | 4 | yes |
| remap_schema | text | OLD:NEW | no |
| remap_tablespace | text | OLD_TS:NEW_TS | no |
| dry_run | boolean | true | yes |

Use AWX credentials for SSH access and Oracle secrets. Avoid storing database passwords in Git.
