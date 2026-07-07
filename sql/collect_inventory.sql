-- Collect Oracle schema inventory for export/import comparison.
-- Args: 1=schema CSV, 2=row count mode FAST|BALANCED|FULL, 3=critical table CSV OWNER.TABLE
set pagesize 0 linesize 32767 trimspool on feedback off verify off heading off echo off termout on serveroutput on size unlimited
whenever sqlerror exit sql.sqlcode

define schema_csv='&1'
define row_count_mode='&2'
define critical_tables='&3'

prompt DATABASE_INFO|NAME|VALUE
select 'DATABASE_INFO|DB_NAME|' || name from v$database;
select 'DATABASE_INFO|INSTANCE_NAME|' || instance_name from v$instance;
select 'DATABASE_INFO|VERSION|' || version from v$instance;
select 'DATABASE_INFO|HOST_NAME|' || host_name from v$instance;
select 'DATABASE_INFO|STARTUP_TIME|' || to_char(startup_time,'YYYY-MM-DD HH24:MI:SS') from v$instance;
select 'DATABASE_INFO|COMPATIBLE|' || value from v$parameter where name='compatible';
select 'DATABASE_INFO|DB_BLOCK_SIZE|' || value from v$parameter where name='db_block_size';
select 'DATABASE_INFO|NLS_CHARACTERSET|' || value from nls_database_parameters where parameter='NLS_CHARACTERSET';
select 'DATABASE_INFO|NLS_NCHAR_CHARACTERSET|' || value from nls_database_parameters where parameter='NLS_NCHAR_CHARACTERSET';

with schemas as (
  select trim(regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level)) owner
  from dual connect by regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level) is not null
)
select 'USER_INFO|'||u.username||'|'||u.account_status||'|'||u.default_tablespace||'|'||u.temporary_tablespace||'|'||u.profile
from dba_users u join schemas s on s.owner=u.username
order by u.username;

with schemas as (
  select trim(regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level)) owner
  from dual connect by regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level) is not null
)
select 'OBJECT_COUNT|'||owner||'|'||object_type||'|'||count(*)
from dba_objects join schemas using(owner)
group by owner, object_type
order by owner, object_type;

with schemas as (
  select trim(regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level)) owner
  from dual connect by regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level) is not null
)
select 'INVALID_OBJECT|'||owner||'|'||object_type||'|'||object_name
from dba_objects join schemas using(owner)
where status <> 'VALID'
order by owner, object_type, object_name;

with schemas as (
  select trim(regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level)) owner
  from dual connect by regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level) is not null
)
select 'SEGMENT_SIZE|'||owner||'|'||tablespace_name||'|'||segment_type||'|'||sum(bytes)
from dba_segments join schemas using(owner)
group by owner, tablespace_name, segment_type
order by owner, tablespace_name, segment_type;

with schemas as (
  select trim(regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level)) owner
  from dual connect by regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level) is not null
)
select 'TABLESPACE_USAGE|'||s.owner||'|'||s.tablespace_name||'|'||sum(s.bytes)
from dba_segments s join schemas sc on sc.owner=s.owner
group by s.owner, s.tablespace_name
order by s.owner, s.tablespace_name;

with schemas as (
  select trim(regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level)) owner
  from dual connect by regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level) is not null
)
select 'ROW_COUNT|'||owner||'|'||table_name||'|'||nvl(to_char(num_rows),'UNKNOWN')||'|STATS|'||nvl(to_char(last_analyzed,'YYYY-MM-DD HH24:MI:SS'),'NEVER')
from dba_tables join schemas using(owner)
order by owner, table_name;


prompt ROW_COUNT_MODE|&&row_count_mode

declare
  l_count number;
  l_sql varchar2(4000);
  l_mode varchar2(30) := upper('&&row_count_mode');
  l_critical varchar2(32767) := upper('&&critical_tables');
  function is_critical(p_owner varchar2, p_name varchar2) return boolean is
  begin
    return instr(',' || l_critical || ',', ',' || upper(p_owner) || '.' || upper(p_name) || ',') > 0;
  end;
begin
  if l_mode in ('FULL','BALANCED') then
    for r in (
      with schemas as (
        select trim(regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level)) owner
        from dual connect by regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level) is not null
      )
      select owner, table_name from dba_tables join schemas using(owner)
      where nested = 'NO'
      order by owner, table_name
    ) loop
      if l_mode = 'FULL' or is_critical(r.owner, r.table_name) then
        l_sql := 'select count(*) from "' || r.owner || '"."' || r.table_name || '"';
        execute immediate l_sql into l_count;
        dbms_output.put_line('ROW_COUNT_REAL|' || r.owner || '|' || r.table_name || '|' || l_count);
      end if;
    end loop;
  end if;
end;
/

with schemas as (
  select trim(regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level)) owner
  from dual connect by regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level) is not null
)
select 'MV_ROW_COUNT|'||owner||'|'||mview_name||'|'||nvl(to_char(num_rows),'UNKNOWN')||'|STATS|'||nvl(to_char(last_analyzed,'YYYY-MM-DD HH24:MI:SS'),'NEVER')
from dba_mviews join schemas using(owner)
order by owner, mview_name;

with schemas as (
  select trim(regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level)) owner
  from dual connect by regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level) is not null
)
select 'ROLE_GRANT|'||grantee||'|'||granted_role||'|'||admin_option||'|'||default_role
from dba_role_privs join schemas on schemas.owner=grantee
order by grantee, granted_role;

with schemas as (
  select trim(regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level)) owner
  from dual connect by regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level) is not null
)
select 'SYS_PRIV|'||grantee||'|'||privilege||'|'||admin_option
from dba_sys_privs join schemas on schemas.owner=grantee
order by grantee, privilege;

with schemas as (
  select trim(regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level)) owner
  from dual connect by regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level) is not null
)
select 'TAB_PRIV|'||owner||'|'||table_name||'|'||grantee||'|'||privilege||'|'||grantable
from dba_tab_privs join schemas using(owner)
order by owner, table_name, grantee, privilege;

with schemas as (
  select trim(regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level)) owner
  from dual connect by regexp_substr(upper('&&schema_csv'), '[^,]+', 1, level) is not null
)
select 'QUOTA|'||username||'|'||tablespace_name||'|'||bytes||'|'||max_bytes
from dba_ts_quotas join schemas on schemas.owner=username
order by username, tablespace_name;

prompt INVENTORY_END|OK
exit
