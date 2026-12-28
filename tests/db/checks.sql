\set QUIET on
set client_min_messages = warning;
grant select, insert, update, delete on public.invoice_documents to authenticated;

-- Tries a save as p_email; returns 'ok' or the error code.
create function pg_temp.save(p_email text, p_type text, p_no text, p_party text, p_pod text,
                             p_bank text, p_country text default '') returns text language plpgsql as $$
begin
  perform set_config('request.jwt.claims', (select jsonb_build_object('sub', id, 'email', email)::text
    from auth.users where email = p_email), true);
  set local role authenticated;
  insert into public.invoice_documents (doc_type, doc_no, party_name, pod, data)
  values (p_type, p_no, p_party, p_pod,
          jsonb_strip_nulls(jsonb_build_object('bankAccount', p_bank, 'qtBuyerCountry', p_country)));
  reset role; perform set_config('request.jwt.claims', '', true);
  return 'ok';
exception when others then
  reset role; perform set_config('request.jwt.claims', '', true);
  return sqlstate;
end $$;
create function pg_temp.want(p_expected text, p_got text, p_what text) returns void language plpgsql as $$
begin
  if p_got is distinct from p_expected then raise exception 'FAILED %: wanted %, got %', p_what, p_expected, p_got; end if;
end $$;
\o /dev/null
\set ops '''ops@micbacindia.com'''
\set exp '''exports@micbacindia.com'''

-- Bank rule
select pg_temp.want('MB001', pg_temp.save(:exp,'proforma','B/1/26-27','Acme','St. Petersburg Port, Russia','yes_bank'), 'Russian port, Yes Bank');
select pg_temp.want('ok',    pg_temp.save(:exp,'proforma','B/1/26-27','Acme','St. Petersburg Port, Russia','sberbank'), 'Russian port, Sberbank');
select pg_temp.want('MB001', pg_temp.save(:ops,'invoice','B/2/26-27','Acme','Ust-Luga','dbs'), 'port typed without Russia');
select pg_temp.want('MB001', pg_temp.save(:ops,'invoice','B/2/26-27','Acme','НОВОРОССИЙСК','dbs'), 'Cyrillic, capitals');
select pg_temp.want('MB001', pg_temp.save(:ops,'invoice','B/2/26-27','Acme','RUVVO','dbs'), 'port code');
select pg_temp.want('MB001', pg_temp.save(:ops,'invoice','B/2/26-27','Acme','Vladivostok',null), 'bank missing');
select pg_temp.want('MB001', pg_temp.save(:ops,'invoice','B/2/26-27','Acme','Hai Phong Port, Vietnam','sberbank'), 'Sberbank, not Russian');
select pg_temp.want('ok',    pg_temp.save(:ops,'invoice','B/2/26-27','Acme','Rostock, Germany','dbs'), 'Rostock is not Rostov');
select pg_temp.want('MB001', pg_temp.save(:ops,'quotation','B/3/26-27','Acme','To be discussed','dbs','RUSSIA'), 'quotation buyer country');
select pg_temp.want('ok',    pg_temp.save(:ops,'invoice','B/3/26-27','Acme','Jebel Ali','dbs','Russia'), 'leftover country on an invoice');

-- Number rule
select pg_temp.want('ok',    pg_temp.save(:ops,'quotation','N/1/26-27','Blue River Carbon','X','dbs'), 'new number');
select pg_temp.want('ok',    pg_temp.save(:ops,'quotation','N/1/26-27','Blue River Carbon','X','dbs'), 'same document again');
select pg_temp.want('ok',    pg_temp.save(:ops,'quotation','n/1/26-27 ','BLUE RIVER CARBON, JSC','X','dbs'), 'name extended');
select pg_temp.want('MB002', pg_temp.save(:ops,'quotation','n/1/26-27 ','Other Ltd','X','dbs'), 'other customer, other case/space');
select pg_temp.want('MB002', pg_temp.save(:exp,'quotation','N/1/26-27','Other Ltd','X','dbs'), 'number exports cannot see');
select pg_temp.want('MB002', pg_temp.save(:exp,'quotation','N/1/26-27','','X','dbs'), 'blank customer');
select pg_temp.want('ok',    pg_temp.save(:exp,'proforma','N/1/26-27','Other Ltd','X','dbs'), 'other document type');
select pg_temp.want('ok',    pg_temp.save(:exp,'quotation','N/2/26-27','ÖRNEK İÇ A.Ş.','X','dbs'), 'Turkish name');
select pg_temp.want('ok',    pg_temp.save(:exp,'quotation','N/2/26-27','ÖRNEK İÇ A.Ş.','X','dbs'), 'Turkish name again');
select pg_temp.want('ok',    pg_temp.save(:exp,'quotation','N/4/26-27','LLC','X','dbs'), 'short name');
select pg_temp.want('MB002', pg_temp.save(:exp,'quotation','N/4/26-27','LLC Sample Trading','X','dbs'), 'short name is not a match');

-- Privileged sessions are exempt; a number that already has two customers
-- stays usable by both of them and nobody else.
insert into public.invoice_documents (doc_type, doc_no, party_name, pod, data, created_by, created_by_email)
select 'quotation', 'N/3/26-27', p, 'Moscow', '{"bankAccount":"dbs"}', id, email
from auth.users, unnest(array['First Co', 'Second Co']) p where email = 'ops@micbacindia.com';
select pg_temp.want('ok',    pg_temp.save(:exp,'quotation','N/3/26-27','Second Co','X','dbs'), 'existing clash, known customer');
select pg_temp.want('MB002', pg_temp.save(:exp,'quotation','N/3/26-27','Third Co','X','dbs'), 'existing clash, new customer');

-- Access rules still hold, and outsiders can't probe for used numbers.
select pg_temp.want('42501', pg_temp.save(:exp,'invoice','N/9/26-27','Acme','X','dbs'), 'exports commercial invoice');
select pg_temp.want('42501', pg_temp.save('outsider@example.com','quotation','N/1/26-27','Zed','X','dbs'), 'outsider');

-- Updates by the API are checked too; an unrelated edit of an old row is not.
create function pg_temp.upd(p_set text, p_where text) returns text language plpgsql as $$
begin
  perform set_config('request.jwt.claims', (select jsonb_build_object('sub', id, 'email', email)::text
    from auth.users where email = 'ops@micbacindia.com'), true);
  set local role authenticated;
  execute 'update public.invoice_documents set ' || p_set || ' where ' || p_where;
  reset role; perform set_config('request.jwt.claims', '', true);
  return 'ok';
exception when others then
  reset role; perform set_config('request.jwt.claims', '', true);
  return sqlstate;
end $$;
select pg_temp.want('MB001', pg_temp.upd($$pod = 'Murmansk'$$, $$doc_no = 'B/2/26-27'$$), 'update port');
select pg_temp.want('MB002', pg_temp.upd($$doc_no = 'N/1/26-27', doc_type = 'quotation'$$, $$doc_no = 'B/2/26-27'$$), 'update number');
select pg_temp.want('ok',    pg_temp.upd($$items = 3$$, $$doc_no = 'N/3/26-27' and party_name = 'First Co'$$), 'unrelated edit of an old row');

-- A skipped number stays skipped after it is re-issued.
select pg_temp.want('ok', pg_temp.save(:ops,'proforma','MIPLWB/PI/003/26-27','Acme','X','dbs'), 'proforma 003');
select pg_temp.want('ok', pg_temp.save(:ops,'proforma','MIPLWB/PI/1203/26-27','Acme','X','dbs'), 'proforma 1203');
select set_config('request.jwt.claims', '{"email":"exports@micbacindia.com"}', false);
select pg_temp.want('1203', public.invoice_max_seq('proforma','MIPLWB/PI/','26-27')::text, 'before the skip');
select set_config('request.jwt.claims', '', false);
update public.invoice_documents set exclude_from_numbering = true where doc_no = 'MIPLWB/PI/1203/26-27';
select pg_temp.want('ok', pg_temp.save(:ops,'proforma','MIPLWB/PI/1203/26-27','Acme','X','dbs'), 'proforma 1203 re-issued');
select set_config('request.jwt.claims', '{"email":"exports@micbacindia.com"}', false);
select pg_temp.want('3', public.invoice_max_seq('proforma','MIPLWB/PI/','26-27')::text, 'after skip and re-issue');
\o
\echo 'all database checks passed'
