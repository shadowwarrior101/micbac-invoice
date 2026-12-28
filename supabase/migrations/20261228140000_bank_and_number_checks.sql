-- Two rules the site already tries to follow, now enforced on save so an
-- outdated browser tab can't skip them:
--   MB001  Russian business must use Sberbank, and only Russian business may.
--   MB002  A document number already used for one customer can't be given to
--          a different customer. Re-issuing for the same customer is fine.
-- Existing rows are not touched or re-checked. Privileged sessions with no JWT
-- (SQL editor, imports) are exempt, as in invoice_documents_stamp().

-- Same logic as mentionsRussia() in js/bank-rules.js. tests/bank-rules.test.js
-- fails if the two name lists differ: change both together.
create function public.invoice_mentions_russia(p_text text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select exists (
    select 1
    from unnest(array[
      -- RUSSIA_NAMES start
      'russia', 'russian federation', 'россия', 'российская федерация',
      'novorossiysk', 'novorossiisk', 'novorossisk', 'tuapse', 'taganrog', 'azov',
      'rostov', 'kavkaz', 'astrakhan', 'makhachkala',
      'st petersburg', 'saint petersburg', 'sankt peterburg', 'ust luga',
      'primorsk', 'vysotsk', 'kronstadt', 'bronka', 'kaliningrad', 'baltiysk',
      'murmansk', 'arkhangelsk', 'archangelsk',
      'vladivostok', 'vostochny', 'vostochnyy', 'kozmino', 'nakhodka', 'vanino',
      'korsakov', 'magadan', 'petropavlovsk kamchatsky', 'petropavlovsk kamchatskiy',
      'moscow', 'moskva',
      'владивосток', 'новороссийск', 'санкт петербург', 'москва'
      -- RUSSIA_NAMES end
    ]) as n(name)
    where position(' ' || n.name || ' ' in
      ' ' || regexp_replace(lower(coalesce(p_text, '') collate "und-x-icu"),
                            '[^a-z0-9Ѐ-ӿ]+', ' ', 'g') || ' ') > 0
  )
  -- UN/LOCODE typed on its own, e.g. RUVVO or RU LED (upper-case only).
  or coalesce(p_text, '') ~ '(^|[^A-Za-z0-9])RU ?[A-Z2-9]{3}($|[^A-Za-z0-9])';
$$;

-- Same customer = same name ignoring case and punctuation, or one name is the
-- other with words added at the end ("Blue River Carbon" / "... Carbon JSC").
create function public.invoice_same_party(p_a text, p_b text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select n.a = n.b
    or (length(n.a) >= 4 and starts_with(n.b, n.a || ' '))
    or (length(n.b) >= 4 and starts_with(n.a, n.b || ' '))
  from (
    select
      trim(regexp_replace(lower(coalesce(p_a, '') collate "und-x-icu"), '[^[:alnum:]]+', ' ', 'g')) as a,
      trim(regexp_replace(lower(coalesce(p_b, '') collate "und-x-icu"), '[^[:alnum:]]+', ' ', 'g')) as b
  ) n;
$$;

-- Security definer: a restricted user must be stopped from reusing a number
-- on a document they can't see. The error never says whose number it is.
create function public.invoice_documents_check()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_no     text := upper(trim(new.doc_no));
  v_russia boolean;
  v_bank   text := coalesce(new.data ->> 'bankAccount', '');
begin
  -- No JWT: privileged session. No invoice access: RLS rejects the row anyway,
  -- so don't let the error reveal which numbers exist.
  if auth.uid() is null or public.invoice_access() is null then
    return new;
  end if;

  if tg_op = 'INSERT'
     or (new.doc_type, new.pod, new.data) is distinct from (old.doc_type, old.pod, old.data) then
    -- Buyer Country is a quotation field; other types can carry a stale value.
    v_russia := public.invoice_mentions_russia(new.pod)
      or (new.doc_type = 'quotation'
          and public.invoice_mentions_russia(new.data ->> 'qtBuyerCountry'));
    if v_russia and v_bank <> 'sberbank' then
      raise exception 'Russian destination/customer: only the Sberbank account is allowed'
        using errcode = 'MB001';
    elsif not v_russia and v_bank = 'sberbank' then
      raise exception 'Sberbank is only allowed for Russian destinations/customers'
        using errcode = 'MB001';
    end if;
  end if;

  if tg_op = 'INSERT'
     or (new.doc_type, new.doc_no, new.party_name) is distinct from (old.doc_type, old.doc_no, old.party_name) then
    -- Two people saving the same new number at once: the second waits, then
    -- sees the first one's row.
    perform pg_advisory_xact_lock(hashtextextended('invoice_documents:' || new.doc_type || ':' || v_no, 0));
    -- Numbers that already have several customers (from before this check) stay
    -- usable by each of those customers.
    if exists (
      select 1 from public.invoice_documents d
      where d.doc_type = new.doc_type and upper(trim(d.doc_no)) = v_no and d.id <> new.id
    ) and not exists (
      select 1 from public.invoice_documents d
      where d.doc_type = new.doc_type and upper(trim(d.doc_no)) = v_no and d.id <> new.id
        and public.invoice_same_party(d.party_name, new.party_name)
    ) then
      raise exception 'Number % is already used for a different customer', v_no
        using errcode = 'MB002';
    end if;
  end if;

  return new;
end;
$$;

revoke all on function public.invoice_mentions_russia(text) from public, anon, authenticated;
revoke all on function public.invoice_same_party(text, text) from public, anon, authenticated;
revoke all on function public.invoice_documents_check() from public, anon, authenticated;

create trigger invoice_documents_check
  before insert or update on public.invoice_documents
  for each row execute function public.invoice_documents_check();
