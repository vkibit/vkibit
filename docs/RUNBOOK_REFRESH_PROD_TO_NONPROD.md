# Runbook complet — Refresh Oracle PROD vers Hors-PROD via Git, AWX et Data Pump

## 1. Objectif du runbook

Ce runbook décrit le déploiement et l’exécution de bout en bout du pipeline de refresh Oracle depuis une base **PROD source** vers une base **hors-PROD cible** à l’aide de :

- Git / GitLab pour le versioning, la revue et la traçabilité ;
- AWX pour l’orchestration contrôlée ;
- Ansible pour l’exécution ;
- Oracle Data Pump pour l’export/import ;
- SSH/SCP/SFTP/rsync ou filesystem partagé pour le transfert des dumps ;
- manifests, checksums, inventaires et rapports pour la preuve d’exécution.

Le runbook est conçu pour un environnement **AIX 7 / Oracle 11g et 19c**, avec exigences fortes de robustesse, sécurité, idempotence et auditabilité.

---

## 2. Périmètre

### 2.1 Inclus

- Préparation Git du projet pipeline.
- Paramétrage GitLab / AWX.
- Préparation des credentials.
- Déploiement du pipeline sur le nœud d’exécution AWX ou bastion d’automatisation.
- Refresh schéma(s) PROD vers hors-PROD.
- Export Data Pump source.
- Inventaire source.
- Validation des dumps source.
- Transfert des dumps source vers cible.
- Validation des dumps transférés côté cible.
- Préparation/alignement cible.
- Import Data Pump cible.
- Inventaire cible.
- Comparaison source/cible.
- Rapport final et archivage.

### 2.2 Exclus ou à traiter par procédures séparées

- Clonage physique RMAN.
- Migration Transportable Tablespaces.
- Masquage/anonymisation métier avancé post-refresh.
- Validation applicative fonctionnelle.
- Bascule DNS ou applicative.
- Purge définitive de données cible hors politique de rétention.

---

## 3. Rôles et responsabilités

| Rôle | Responsabilités |
|---|---|
| DBA PROD | Valide la source, les schémas, les privilèges, la fenêtre d’export et la cohérence attendue. |
| DBA hors-PROD | Valide la cible, les tablespaces, users, quotas, chemins Data Pump et import. |
| Exploitation / OPS | Valide les filesystems AIX, SSH, espace disque, réseau et supervision. |
| Sécurité | Valide les credentials, le mode de transfert, le stockage des dumps et les accès. |
| Release manager | Valide le ticket de changement et la fenêtre d’exécution. |
| Équipe applicative | Valide les schémas à rafraîchir et réalise les tests applicatifs post-refresh. |
| Administrateur AWX | Configure project, inventory, credentials, templates et droits d’exécution. |

---

## 4. Pré-requis techniques

### 4.1 Côté Git / GitLab

- Dépôt GitLab créé pour le pipeline.
- Branche protégée pour la version de référence, par exemple `main` ou `master`.
- Merge request obligatoire pour modification du pipeline.
- Tag recommandé pour version production, par exemple `v1.0.0-prod`.
- Accès lecture AWX au dépôt Git.
- Secrets exclus du dépôt.

### 4.2 Côté AWX

- AWX opérationnel.
- Project AWX pointant vers le dépôt GitLab.
- Inventory contenant les hôtes source, cible et/ou bastion.
- Credentials SSH configurés.
- Credentials Oracle gérés hors Git, idéalement via Oracle Wallet ou variables sécurisées AWX.
- Job Template créé à partir du playbook `ansible/playbooks/oracle_expimp_pipeline.yml`.
- Survey AWX activé pour les variables de refresh.

### 4.3 Côté AIX

Sur source, cible et/ou bastion selon architecture :

- `bash` disponible.
- `ssh` disponible.
- `scp`, `sftp` ou `rsync` selon méthode retenue.
- `cksum` ou `sum` disponible ; `openssl` ou `sha256sum` recommandé pour SHA-256.
- Accès filesystem Data Pump source et cible.
- Espace disque suffisant pour dumps, logs et manifests.
- Permissions Unix permettant au compte Oracle de lire/écrire les dumps.

### 4.4 Côté Oracle

- Oracle 11g ou 19c installé.
- `sqlplus`, `expdp`, `impdp` présents sous les `ORACLE_HOME` déclarés.
- Directory Oracle Data Pump source existant ou validé.
- Directory Oracle Data Pump cible existant ou validé.
- Compte technique avec droits minimaux :
  - lecture des vues DBA nécessaires ;
  - `DATAPUMP_EXP_FULL_DATABASE` si nécessaire côté source ;
  - `DATAPUMP_IMP_FULL_DATABASE` si nécessaire côté cible ;
  - droits sur directories Data Pump ;
  - droits nécessaires à la création/rejeu des objets selon stratégie.
- Oracle Wallet recommandé pour éviter les mots de passe inline.

---

## 5. Préparation Git

### 5.1 Cloner le dépôt

```bash
git clone <gitlab_url>/<group>/<project>.git
cd <project>
```

### 5.2 Vérifier la branche

```bash
git status --short
git branch --show-current
git log --oneline -5
```

### 5.3 Créer une branche de préparation si adaptation locale

```bash
git checkout -b refresh/prod-to-hp-<ticket>
```

### 5.4 Adapter uniquement les fichiers non secrets

Les fichiers suivants peuvent être adaptés puis versionnés :

- `README.md` ;
- `docs/*.md` ;
- `ansible/playbooks/*.yml` ;
- `ansible/templates/migration.env.j2` ;
- éventuellement `config/migration.env.example`.

Ne jamais committer :

- `config/migration.env` réel ;
- mots de passe Oracle ;
- dumps `.dmp` ;
- logs contenant informations sensibles ;
- Wallets Oracle ;
- clés SSH privées.

### 5.5 Committer et pousser

```bash
git add <files>
git commit -m "Prepare PROD to non-PROD refresh runbook/config"
git push origin refresh/prod-to-hp-<ticket>
```

### 5.6 Ouvrir une Merge Request

La MR doit contenir :

- le ticket de changement ;
- le périmètre des schémas ;
- la fenêtre d’exécution ;
- la méthode de transfert ;
- le mode de contrôle row count ;
- les risques connus ;
- le plan de retour arrière.

---

## 6. Préparation AWX

### 6.1 Créer ou mettre à jour le Project AWX

Paramètres recommandés :

| Paramètre | Valeur attendue |
|---|---|
| SCM Type | Git |
| SCM URL | URL GitLab du dépôt |
| SCM Branch/Tag | branche validée ou tag production |
| Update Revision on Launch | activé |
| Clean | activé si politique AWX le permet |
| Delete on Update | désactivé sauf besoin explicite |

### 6.2 Créer l’Inventory

Deux modèles sont possibles.

#### Modèle A — exécution locale sur bastion/AWX execution node

Le pipeline est lancé depuis `localhost` AWX et pilote les transferts via SSH.

```ini
[oracle_pipeline_controller]
localhost ansible_connection=local
```

#### Modèle B — exécution depuis un bastion d’automatisation

```ini
[oracle_pipeline_controller]
aix-auto-01 ansible_user=oracle
```

### 6.3 Créer les Credentials

Credentials recommandés :

| Credential | Usage |
|---|---|
| SSH source/cible | transfert dumps, contrôle distant, accès AIX |
| SCM GitLab | synchronisation AWX Project |
| Oracle Wallet | connexions `SOURCE_CONNECT` et `TARGET_CONNECT` sans mot de passe inline |
| Vault / secret externe | injection de variables sensibles si Wallet indisponible |

### 6.4 Créer le Job Template principal

| Champ AWX | Valeur |
|---|---|
| Name | `Oracle Refresh PROD to NonPROD` |
| Job Type | Run |
| Inventory | inventory pipeline |
| Project | projet GitLab pipeline |
| Playbook | `ansible/playbooks/oracle_expimp_pipeline.yml` |
| Credentials | SSH + SCM + secrets requis |
| Privilege Escalation | désactivé sauf validation OPS |
| Survey | activé |
| Verbosity | 1 à 2 en standard, 3 en diagnostic |
| Timeout | adapté à la volumétrie |

### 6.5 Survey AWX recommandé

| Variable | Exemple | Obligatoire | Commentaire |
|---|---|---:|---|
| `change_ticket` | `CHG-20260707-001` | oui | Ticket approuvé. |
| `migration_name` | `refresh_prod_to_recette` | oui | Nom lisible sans espaces. |
| `dry_run` | `true` puis `false` | oui | Toujours faire un dry-run d’abord. |
| `source_host` | `aix-prod-01` | oui | Hôte source PROD. |
| `target_host` | `aix-rec-01` | oui | Hôte cible hors-PROD. |
| `source_oracle_home` | `/u01/app/oracle/product/11.2.0/dbhome_1` | oui | Oracle Home source. |
| `target_oracle_home` | `/u01/app/oracle/product/19.0.0/dbhome_1` | oui | Oracle Home cible. |
| `source_oracle_sid` | `PROD11G` | oui | SID source. |
| `target_oracle_sid` | `REC19C` | oui | SID cible. |
| `source_connect` | `/@PROD_DPIPE` | oui | Wallet recommandé. |
| `target_connect` | `/@REC_DPIPE` | oui | Wallet recommandé. |
| `schemas` | `APP,REF,FIN` | oui | Liste des schémas. |
| `source_datapump_dir_name` | `DPUMP_EXP_DIR` | oui | Directory Oracle source. |
| `source_datapump_path` | `/u01/datapump/export` | oui | Chemin AIX source. |
| `target_datapump_dir_name` | `DPUMP_IMP_DIR` | oui | Directory Oracle cible. |
| `target_datapump_path` | `/u01/datapump/import` | oui | Chemin AIX cible. |
| `transfer_method` | `rsync` ou `scp` | oui | Selon validation sécurité. |
| `checksum_method` | `sha256` | oui | `cksum` si SHA-256 indisponible. |
| `export_parallel` | `4` | oui | À calibrer I/O source. |
| `import_parallel` | `4` | oui | À calibrer I/O cible. |
| `row_count_mode` | `FAST` | oui | `BALANCED` pour tables critiques. |
| `critical_tables` | `APP.ORDERS,APP.CUSTOMERS` | non | Utilisé en `BALANCED`. |
| `remap_schema` | `APP:APP_REC` | non | Si refresh vers autre schema. |
| `remap_tablespace` | `PROD_TS:REC_TS` | non | Si tablespaces différents. |
| `table_exists_action` | `REPLACE` ou `SKIP` | oui | `REPLACE` exige autorisation destructive. |
| `allow_destructive_import` | `false` par défaut | oui | `true` uniquement avec validation. |
| `allow_sysdba_connect` | `false` | oui | Break-glass uniquement. |
| `allow_inline_passwords` | `false` | oui | Break-glass uniquement. |

---

## 7. Préparation Oracle source PROD

### 7.1 Vérifier le directory Data Pump source

```sql
select directory_name, directory_path
from dba_directories
where directory_name = 'DPUMP_EXP_DIR';
```

### 7.2 Vérifier l’espace source AIX

```bash
df -Pk /u01/datapump/export
```

### 7.3 Vérifier les droits du compte Oracle

```bash
id oracle
ls -ld /u01/datapump/export
```

### 7.4 Vérifier les schémas à exporter

```sql
select username, account_status, default_tablespace, temporary_tablespace
from dba_users
where username in ('APP','REF','FIN')
order by username;
```

### 7.5 Recommandations PROD

- Ne pas lancer de refresh sans ticket approuvé.
- Prévenir les équipes applicatives.
- Confirmer la cohérence attendue : `FLASHBACK_TIME=SYSTIMESTAMP` recommandé.
- Confirmer que les dumps PROD sont stockés dans un emplacement sécurisé.
- Confirmer la stratégie de purge des dumps après validation.

---

## 8. Préparation Oracle cible hors-PROD

### 8.1 Sauvegarde ou point de retour cible

Avant import destructif, réaliser au choix :

- snapshot VM/storage ;
- backup RMAN cible ;
- export Data Pump de sécurité des schémas cible ;
- validation écrite que la cible peut être écrasée.

### 8.2 Vérifier le directory Data Pump cible

```sql
select directory_name, directory_path
from dba_directories
where directory_name = 'DPUMP_IMP_DIR';
```

### 8.3 Vérifier l’espace cible AIX

```bash
df -Pk /u01/datapump/import
```

### 8.4 Vérifier les tablespaces cible

```sql
select tablespace_name, status, contents
from dba_tablespaces
order by tablespace_name;
```

### 8.5 Vérifier les users cible

```sql
select username, account_status, default_tablespace, temporary_tablespace
from dba_users
where username in ('APP','REF','FIN')
order by username;
```

---

## 9. Préparation du fichier d’environnement

Le pipeline utilise un fichier `config/migration.env` généré par AWX ou préparé temporairement côté bastion.

### 9.1 Exemple minimal hors secret

```bash
RUN_ID="$(date +%Y%m%d_%H%M%S)"
MIGRATION_NAME="refresh_prod_to_recette"
CHANGE_TICKET="CHG-20260707-001"
DRY_RUN="true"
STRICT_MODE="true"
REQUIRE_CHANGE_TICKET="true"
ALLOW_SYSDBA_CONNECT="false"
ALLOW_INLINE_PASSWORDS="false"
ALLOW_DESTRUCTIVE_IMPORT="false"
ALLOW_OVERWRITE_ARTIFACTS="false"

SOURCE_HOST="aix-prod-01"
SOURCE_ORACLE_HOME="/u01/app/oracle/product/11.2.0/dbhome_1"
SOURCE_ORACLE_SID="PROD11G"
SOURCE_CONNECT="/@PROD_DPIPE"
SOURCE_DATAPUMP_DIR_NAME="DPUMP_EXP_DIR"
SOURCE_DATAPUMP_PATH="/u01/datapump/export"

TARGET_HOST="aix-rec-01"
TARGET_ORACLE_HOME="/u01/app/oracle/product/19.0.0/dbhome_1"
TARGET_ORACLE_SID="REC19C"
TARGET_CONNECT="/@REC_DPIPE"
TARGET_DATAPUMP_DIR_NAME="DPUMP_IMP_DIR"
TARGET_DATAPUMP_PATH="/u01/datapump/import"

SCHEMAS="APP,REF,FIN"
EXPORT_PARALLEL="4"
IMPORT_PARALLEL="4"
COMPRESSION_MODE="METADATA_ONLY"
FLASHBACK_TIME="SYSTIMESTAMP"
EXCLUDE_STATISTICS="true"
TABLE_EXISTS_ACTION="SKIP"
TRANSFORM_SEGMENT_ATTRIBUTES="N"
REMAP_SCHEMA=""
REMAP_TABLESPACE="PROD_TS:REC_TS"

ROW_COUNT_MODE="FAST"
CRITICAL_TABLES=""
ROW_COUNT_TOLERANCE="0"
TRANSFER_METHOD="rsync"
TRANSFER_PARALLEL="2"
SSH_USER="oracle"
SSH_OPTS="-o BatchMode=yes -o StrictHostKeyChecking=accept-new"
CHECKSUM_METHOD="sha256"
RETRANSFER_ON_CHECKSUM_FAILURE="true"

WORK_ROOT="./work"
LOG_ROOT="./logs"
REPORT_ROOT="./reports"
MANIFEST_ROOT="./manifests"
LOCK_ROOT="./work/locks"
```

### 9.2 Cas import destructif cible

Si le refresh doit remplacer les objets existants hors-PROD :

```bash
TABLE_EXISTS_ACTION="REPLACE"
ALLOW_DESTRUCTIVE_IMPORT="true"
```

Cette option doit être explicitement validée dans le ticket de changement.

---

## 10. Exécution contrôlée via AWX

### 10.1 Étape 1 — Synchroniser le Project AWX

Dans AWX :

1. Ouvrir le Project du pipeline.
2. Cliquer sur **Sync**.
3. Vérifier que la révision Git attendue est bien récupérée.
4. Vérifier l’absence d’erreur SCM.

### 10.2 Étape 2 — Lancer un dry-run

Dans le Job Template :

1. Cliquer sur **Launch**.
2. Renseigner le survey.
3. Mettre `dry_run=true`.
4. Vérifier les variables critiques :
   - source PROD ;
   - cible hors-PROD ;
   - schémas ;
   - ticket ;
   - méthode de transfert ;
   - mode destructif ou non.
5. Lancer le job.

### 10.3 Critères de succès du dry-run

Le job doit aller jusqu’à `PIPELINE_FINISHED`.

À vérifier :

- le precheck est généré ;
- les étapes s’enchaînent dans l’ordre ;
- les chemins de sortie sont corrects ;
- le rapport final est produit ;
- aucune variable sensible n’apparaît dans les logs.

### 10.4 Étape 3 — Revue go/no-go avant réel

Avant `dry_run=false`, valider :

- ticket approuvé ;
- fenêtre ouverte ;
- source PROD confirmée ;
- cible hors-PROD confirmée ;
- backup/snapshot cible disponible si import destructif ;
- espace source/cible suffisant ;
- SSH/transfert validé ;
- directory Data Pump source/cible validés ;
- credentials validés ;
- monitoring prêt ;
- rollback défini.

### 10.5 Étape 4 — Lancer le refresh réel

Relancer le Job Template avec :

```text
dry_run=false
```

Surveiller dans AWX :

- `PRECHECK_DONE` ;
- `SOURCE_INVENTORY_DONE` ;
- `EXPORT_VALIDATED` ;
- `TRANSFER_VALIDATED` ;
- `TARGET_PREPARED` ;
- `IMPORT_VALIDATED` ;
- `TARGET_INVENTORY_DONE` ;
- `COMPARISON_DONE` ;
- `SUCCESS` ou `SUCCESS_WITH_WARNINGS`.

---

## 11. Exécution manuelle contrôlée hors AWX

À utiliser uniquement en diagnostic ou en mode secours.

### 11.1 Préparer le fichier de configuration

```bash
cp config/migration.env.example config/migration.env
vi config/migration.env
chmod 600 config/migration.env
```

### 11.2 Lancer le precheck seul

```bash
./scripts/01_check_prereqs.sh config/migration.env
```

### 11.3 Lancer le pipeline complet

```bash
./run_pipeline.sh config/migration.env
```

### 11.4 Reprendre manuellement une étape

Les étapes sont indépendantes mais partagent `RUN_ID`, `work/`, `manifests/`, `reports/` et `logs/`.

Exemple : relancer uniquement la validation transfert après correction réseau :

```bash
./scripts/07_validate_transfer.sh config/migration.env
```

Ne pas relancer l’export avec le même `RUN_ID` sauf si `ALLOW_OVERWRITE_ARTIFACTS=true` est explicitement accepté.

---

## 12. Déroulé technique de bout en bout

| Ordre | Script | But | Sortie principale |
|---:|---|---|---|
| 1 | `01_check_prereqs.sh` | Précontrôles production | `reports/<RUN_ID>/01_precheck.md` |
| 2 | `02_collect_source_inventory.sh` | Inventaire source | `source_inventory.lst` |
| 3 | `03_prepare_export.sh` | Génération parfile export et manifeste | `expdp_<RUN_ID>.par`, `export_manifest.env` |
| 4 | `04_run_export.sh` | Export Data Pump | dumps + log export |
| 5 | `05_validate_export.sh` | Validation dumps source | `export_files.txt`, `export_checksums.txt` |
| 6 | `06_transfer_dumps.sh` | Transfert source vers cible | `transfer_<RUN_ID>.log` |
| 7 | `07_validate_transfer.sh` | Validation cible taille/checksum | `transfer_validation.md` |
| 8 | `08_prepare_target.sh` | Analyse préparation cible | `target_prepare.lst` |
| 9 | `09_run_import.sh` | Import Data Pump | log import |
| 10 | `10_validate_import.sh` | Validation import | `import_validation.md` |
| 11 | `11_collect_target_inventory.sh` | Inventaire cible | `target_inventory.lst` |
| 12 | `12_compare_inventories.sh` | Comparaison source/cible | `comparison_report.md` |
| 13 | `13_generate_final_report.sh` | Rapport final | `final_export_transfer_import_report.md` |

---

## 13. Contrôles pendant l’exécution

### 13.1 Contrôles AWX

- Surveiller le job en temps réel.
- Vérifier l’absence de fuite de secrets dans stdout.
- Vérifier que chaque statut attendu est atteint.
- Exporter le job output AWX si requis par l’audit.

### 13.2 Contrôles AIX

Source :

```bash
df -Pk /u01/datapump/export
ps -ef | grep expdp
```

Cible :

```bash
df -Pk /u01/datapump/import
ps -ef | grep impdp
```

### 13.3 Contrôles Oracle Data Pump

Source :

```sql
select owner_name, job_name, operation, job_mode, state
from dba_datapump_jobs
order by 1,2;
```

Cible :

```sql
select owner_name, job_name, operation, job_mode, state
from dba_datapump_jobs
order by 1,2;
```

---

## 14. Validation post-refresh

### 14.1 Rapport final

Ouvrir :

```text
reports/<RUN_ID>/final_export_transfer_import_report.md
```

Vérifier :

- statut final ;
- source/cible ;
- schémas ;
- méthode de transfert ;
- checksums ;
- liens vers inventaires ;
- comparaison ;
- verdict opérationnel.

### 14.2 Rapport de comparaison

Ouvrir :

```text
reports/<RUN_ID>/comparison_report.md
```

Contrôler :

- objets manquants ;
- objets supplémentaires ;
- row counts ;
- privilèges ;
- rôles ;
- objets invalides.

### 14.3 Validation Oracle cible

```sql
select owner, object_type, count(*)
from dba_objects
where owner in ('APP','REF','FIN')
group by owner, object_type
order by owner, object_type;

select owner, object_name, object_type, status
from dba_objects
where owner in ('APP','REF','FIN')
and status <> 'VALID'
order by owner, object_type, object_name;
```

### 14.4 Recompilation si nécessaire

À lancer uniquement après validation DBA :

```sql
@?/rdbms/admin/utlrp.sql
```

### 14.5 Statistiques cible

Si les statistiques ont été exclues à l’export :

```sql
begin
  dbms_stats.gather_schema_stats(
    ownname => 'APP',
    cascade => true,
    degree => 4
  );
end;
/
```

Répéter par schéma selon politique DBA.

### 14.6 Validation applicative

L’équipe applicative doit valider :

- connexion applicative ;
- écrans critiques ;
- batchs principaux ;
- jobs planifiés ;
- droits applicatifs ;
- cohérence fonctionnelle.

---

## 15. Gestion des erreurs et reprise

### 15.1 Échec precheck

Actions :

1. Lire `reports/<RUN_ID>/01_precheck.md`.
2. Corriger les prérequis bloquants.
3. Relancer le precheck.
4. Ne pas poursuivre tant que les points bloquants ne sont pas corrigés.

### 15.2 Échec export

Actions :

1. Lire le log export dans le directory Data Pump source.
2. Lire `logs/<RUN_ID>/expdp_<RUN_ID>.console.log` si présent.
3. Corriger espace disque, privilèges, directory ou erreurs Oracle.
4. Relancer avec un nouveau `RUN_ID`, sauf décision explicite d’écrasement.

### 15.3 Échec validation export

Actions :

1. Vérifier présence dumps.
2. Vérifier taille non nulle.
3. Vérifier log export.
4. Corriger puis relancer `05_validate_export.sh`.

### 15.4 Échec transfert

Actions :

1. Vérifier réseau SSH.
2. Vérifier filesystem cible.
3. Vérifier droits cible.
4. Relancer `06_transfer_dumps.sh` puis `07_validate_transfer.sh`.

### 15.5 Échec checksum transfert

Actions :

1. Ne pas importer.
2. Lire `reports/<RUN_ID>/transfer_checksum.diff`.
3. Supprimer ou isoler le fichier cible corrompu.
4. Retransférer depuis les dumps source validés.
5. Relancer `07_validate_transfer.sh`.

### 15.6 Échec préparation cible

Actions :

1. Lire `reports/<RUN_ID>/target_prepare.lst`.
2. Créer directory, users, tablespaces ou quotas manquants selon procédure DBA.
3. Relancer `08_prepare_target.sh`.

### 15.7 Échec import

Actions :

1. Lire le log import.
2. Lire `reports/<RUN_ID>/import_validation.md` si généré.
3. Classer les erreurs : bloquantes, majeures, mineures.
4. Corriger tablespaces, users, grants, remaps ou objets existants.
5. Décider d’un retry avec la même stratégie ou d’un nettoyage cible préalable.

### 15.8 Échec comparaison

Actions :

1. Lire `comparison_report.md`.
2. Identifier objets/row counts/grants invalides.
3. Corriger si nécessaire.
4. Relancer inventaire cible puis comparaison :

```bash
./scripts/11_collect_target_inventory.sh config/migration.env
./scripts/12_compare_inventories.sh config/migration.env
./scripts/13_generate_final_report.sh config/migration.env
```

---

## 16. Plan de retour arrière

### 16.1 Avant import destructif

Le retour arrière repose sur :

- snapshot VM/storage ;
- backup RMAN cible ;
- export Data Pump préalable de la cible ;
- recréation des schémas cible depuis sauvegarde.

### 16.2 Après import non destructif

Si `TABLE_EXISTS_ACTION=SKIP` ou import vers nouveaux schémas :

- drop des schémas nouvellement créés si validé ;
- suppression des objets importés ;
- restauration de grants/profils si modifiés.

### 16.3 Après import destructif

Si `TABLE_EXISTS_ACTION=REPLACE` ou `TRUNCATE` :

- restaurer snapshot/backup ;
- ou réimporter l’export de sécurité cible ;
- puis relancer inventaire et validation applicative.

---

## 17. Archivage et preuves d’exécution

À archiver sous le ticket de changement :

- output AWX ;
- `reports/<RUN_ID>/01_precheck.md` ;
- `reports/<RUN_ID>/source_inventory.lst` ;
- `manifests/<RUN_ID>/export_manifest.env` ;
- `manifests/<RUN_ID>/export_files.txt` ;
- `manifests/<RUN_ID>/export_checksums.txt` ;
- `manifests/<RUN_ID>/target_checksums.txt` ;
- `reports/<RUN_ID>/transfer_validation.md` ;
- `reports/<RUN_ID>/target_prepare.lst` ;
- `reports/<RUN_ID>/import_validation.md` ;
- `reports/<RUN_ID>/target_inventory.lst` ;
- `reports/<RUN_ID>/comparison_report.md` ;
- `reports/<RUN_ID>/final_export_transfer_import_report.md`.

Ne pas archiver les dumps dans un espace non sécurisé.

---

## 18. Purge contrôlée

Après validation DBA, applicative et sécurité :

1. Confirmer que les rapports sont archivés.
2. Confirmer que les dumps ne sont plus nécessaires.
3. Purger les dumps source selon politique PROD.
4. Purger les dumps cible selon politique hors-PROD.
5. Conserver les manifests/checksums selon durée d’audit.

Exemple :

```bash
find /u01/datapump/export -name 'refresh_prod_to_recette_<RUN_ID>*.dmp' -type f -exec rm -f {} \;
find /u01/datapump/import -name 'refresh_prod_to_recette_<RUN_ID>*.dmp' -type f -exec rm -f {} \;
```

La purge doit être validée explicitement dans le ticket.

---

## 19. Checklist go/no-go synthétique

### Avant dry-run

- [ ] Project AWX synchronisé.
- [ ] Inventory AWX validé.
- [ ] Credentials AWX validés.
- [ ] Survey complet.
- [ ] Ticket renseigné.

### Avant run réel

- [ ] Dry-run réussi.
- [ ] Ticket approuvé.
- [ ] Fenêtre ouverte.
- [ ] Source PROD confirmée.
- [ ] Cible hors-PROD confirmée.
- [ ] Backup/snapshot cible validé.
- [ ] Espace source/cible validé.
- [ ] Méthode de transfert validée.
- [ ] Wallet/secrets validés.
- [ ] Stratégie destructive validée si applicable.

### Après run

- [ ] `TRANSFER_VALIDATED` atteint.
- [ ] `IMPORT_VALIDATED` atteint.
- [ ] `COMPARISON_DONE` atteint.
- [ ] Rapport final généré.
- [ ] Écarts revus.
- [ ] Validation DBA réalisée.
- [ ] Validation applicative réalisée.
- [ ] Artefacts archivés.
- [ ] Purge décidée ou planifiée.

---

## 20. Commandes de référence rapides

### Dry-run AWX équivalent manuel

```bash
DRY_RUN="true" ./run_pipeline.sh config/migration.env
```

### Run réel manuel

```bash
DRY_RUN="false" ./run_pipeline.sh config/migration.env
```

### Voir le statut courant

```bash
cat work/<RUN_ID>/status
cat work/<RUN_ID>/status_history.log
```

### Voir le rapport final

```bash
cat reports/<RUN_ID>/final_export_transfer_import_report.md
```

### Voir la comparaison

```bash
cat reports/<RUN_ID>/comparison_report.md
```
