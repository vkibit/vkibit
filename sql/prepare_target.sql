-- Generate target alignment recommendations and ensure Data Pump directory exists.
-- Args: 1=schema CSV, 2=directory name, 3=directory path
set pagesize 0 linesize 32767 trimspool on feedback off verify off heading off echo off termout on
whenever sqlerror exit sql.sqlcode

define schema_csv='&1'
define dir_name='&2'
define dir_path='&3'

prompt TARGET_PREP|BEGIN
select 'TARGET_PREP|DATABASE|'||name from v$database;
select 'TARGET_PREP|VERSION|'||version from v$instance;

prompt TARGET_PREP|DIRECTORY_SQL|Review and execute if the directory is missing
select case when count(*) = 0
       then 'CREATE OR REPLACE DIRECTORY &&dir_name AS ''&&dir_path'';'
       else 'DIRECTORY_EXISTS|&&dir_name'
       end
from dba_directories where directory_name = upper('&&dir_name');

with schemas as (
  select trim(regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level)) username
  from dual connect by regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level) is not null
)
select case when u.username is null
       then 'TARGET_PREP|MISSING_USER|'||s.username||'|CREATE USER '||s.username||' IDENTIFIED BY <secure_password> DEFAULT TABLESPACE <tablespace> TEMPORARY TABLESPACE TEMP;'
       else 'TARGET_PREP|USER_EXISTS|'||s.username||'|'||u.default_tablespace||'|'||u.temporary_tablespace
       end
from schemas s left join dba_users u on u.username=s.username
order by s.username;

prompt TARGET_PREP|END
exit
