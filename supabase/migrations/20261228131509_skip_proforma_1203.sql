-- Proforma MIPLWB/PI/1203/26-27 was numbered by date while the real sequence
-- is at 003, so the next one came out as 1204. The record keeps its number;
-- it's only ignored when working out the next number.
update public.invoice_documents
set exclude_from_numbering = true
where doc_type = 'proforma'
  and upper(trim(doc_no)) = 'MIPLWB/PI/1203/26-27';

-- Every re-issue adds a row, and a new row isn't flagged. So a number is
-- skipped if any of its rows is flagged, or a reprint would undo the skip.
create or replace function public.invoice_max_seq(p_doc_type text, p_prefix text, p_fy text)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  -- rest = what follows the prefix; it must be exactly '<digits>/<fy>'.
  select coalesce(max(split_part(s.rest, '/', 1)::int), 0)
  from (
    select substring(upper(trim(d.doc_no)) from length(p_prefix) + 1) as rest
    from public.invoice_documents d
    where d.doc_type = p_doc_type
      and left(upper(trim(d.doc_no)), length(p_prefix)) = upper(p_prefix)
      and not exists (
        select 1 from public.invoice_documents x
        where x.doc_type = d.doc_type
          and upper(trim(x.doc_no)) = upper(trim(d.doc_no))
          and x.exclude_from_numbering
      )
  ) s
  where public.invoice_access() is not null
    and s.rest ~ '^\d{1,9}/[^/]+$'
    and split_part(s.rest, '/', 2) = p_fy;
$$;
