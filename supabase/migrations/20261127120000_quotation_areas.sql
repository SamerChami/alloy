-- Stage 20d-1 — Quotations: areas, categories, area discounts, payment terms
--
-- Decisions (Samer, 27 Nov 2026):
--   * the paper does not list cabinets. Each AREA of the project (Kitchen,
--     Master bedroom, TV unit ...) is printed as a few CATEGORY rows with one
--     amount each: Cabinets, Countertop, Accessories (others can be added)
--   * one quotation holds every area; it is printed combined or one area at a
--     time under the SAME number
--   * a discount can be given per area AND on the whole quotation
--   * the "includes" sentence of a category is a standard text that can be
--     changed on the quotation
--   * payment terms: a default text, changeable per quotation
--
-- How it is stored:
--   * area      = the line's "section" text (Stage 20a), compared trimmed;
--                 lines with no section form the area ''
--   * category  = new text column on the line, default 'Cabinets'
--   * quotation_areas            one row per area: Arabic name, order, discount,
--                                and the amounts the database works out
--   * quotation_area_categories  one row per area + category: the texts printed
--                                for it and its amount
--   Both are created by the database as soon as a line needs them.
--
-- Money rules (the database is the only place they are computed):
--   area subtotal = sum of its lines
--   area discount = percent: subtotal x value / 100 | amount: value (never more than the subtotal)
--   area net      = subtotal - discount
--   quotation subtotal = sum of the area nets        (was: sum of the lines)
--   then exactly as in Stage 20a: discount on the whole, tax, total.
--   With no area discount every figure is the same as before this stage.

-- ---------------------------------------------------------------------------
-- 1. Settings: default payment terms, the company block, the category list
-- ---------------------------------------------------------------------------
alter table public.pricing_settings
  add column quote_payment_terms_en text not null
    default '50% on signing, 50% ten days before delivery.',
  add column quote_payment_terms_ar text not null
    default '٥٠٪ عند التوقيع، و٥٠٪ قبل التوريد بعشرة أيام.';

create table public.company_settings (
  id          boolean primary key default true check (id),
  name_en     text not null default 'ALLOY',
  name_ar     text,
  address_en  text,
  address_ar  text,
  phone       text,
  email       text,
  tax_reg_no  text,
  updated_at  timestamptz not null default now()
);
insert into public.company_settings (name_en, address_en, address_ar, phone, email, tax_reg_no)
values ('ALLOY', 'Mecca St - Bldg 223, Amman - Jordan', 'شارع مكة - بناية 223، عمّان - الأردن',
        '+962 7 9120 9171', 'sales@alloy-jo.com', '040185699');

create trigger trg_company_settings_updated
  before update on public.company_settings
  for each row execute function public.set_updated_at();

alter table public.company_settings enable row level security;
create policy "company_settings_read" on public.company_settings
  for select using (public.is_office());
create policy "company_settings_admin" on public.company_settings
  for update using (public.is_admin()) with check (public.is_admin());
revoke all on table public.company_settings from anon, authenticated;
grant select, update on table public.company_settings to authenticated;

-- The standard categories. A quotation copies name and sentence when a line
-- first uses the category, so changing this list never changes a quotation.
create table public.quote_categories (
  id          uuid primary key default gen_random_uuid(),
  name_en     text not null check (btrim(name_en) <> ''),
  name_ar     text,
  includes_en text,
  includes_ar text,
  sort_order  integer not null default 0,
  is_active   boolean not null default true
);
create unique index quote_categories_name on public.quote_categories (lower(btrim(name_en)));
insert into public.quote_categories (name_en, name_ar, includes_en, includes_ar, sort_order) values
  ('Cabinets',    'الخزائن',     'Cabinets, end panels, plinth and fillers',
                                 'الخزائن والألواح الجانبية والوزرة والحشوات', 10),
  ('Countertop',  'سطح العمل',   'Countertop', 'سطح العمل', 20),
  ('Accessories', 'الإكسسوارات', 'Lighting, pull-out accessories and trash bin',
                                 'الإنارة وإكسسوارات السحب وسلة المهملات', 30);

alter table public.quote_categories enable row level security;
create policy "quote_categories_office" on public.quote_categories
  using (public.is_office()) with check (public.is_office());
revoke all on table public.quote_categories from anon, authenticated;
grant select, insert, update, delete on table public.quote_categories to authenticated;

-- ---------------------------------------------------------------------------
-- 2. New columns
-- ---------------------------------------------------------------------------
-- Existing quotations get today's default text (a constant default fills the
-- rows without running any trigger); new ones get it from the settings.
alter table public.quotations
  add column payment_terms_en text default '50% on signing, 50% ten days before delivery.',
  add column payment_terms_ar text default '٥٠٪ عند التوقيع، و٥٠٪ قبل التوريد بعشرة أيام.',
  add column area_discount_jod numeric(12,3) not null default 0;   -- sum of the area discounts
alter table public.quotations
  alter column payment_terms_en drop default,
  alter column payment_terms_ar drop default;

alter table public.quotation_items
  add column category text not null default 'Cabinets';

-- ---------------------------------------------------------------------------
-- 3. Areas and their category rows
-- ---------------------------------------------------------------------------
create table public.quotation_areas (
  quotation_id   uuid not null references public.quotations(id) on delete cascade,
  name           text not null default '',       -- = btrim(section); '' = lines with no section
  name_ar        text,
  sort_order     integer not null default 0 check (sort_order between 0 and 1000000),
  discount_kind  text not null default 'amount' check (discount_kind in ('amount', 'percent')),
  discount_value numeric(12,3) not null default 0 check (discount_value >= 0),
  -- worked out by the database:
  subtotal_jod   numeric(12,3) not null default 0,
  discount_jod   numeric(12,3) not null default 0,
  net_jod        numeric(12,3) not null default 0,
  line_count     integer not null default 0,
  primary key (quotation_id, name),
  constraint quotation_areas_discount_percent_max
    check (discount_kind <> 'percent' or discount_value <= 100)
);

create table public.quotation_area_categories (
  quotation_id uuid not null,
  area         text not null default '',
  category     text not null check (btrim(category) <> ''),
  category_ar  text,
  includes_en  text,
  includes_ar  text,
  sort_order   integer not null default 0 check (sort_order between 0 and 1000000),
  -- worked out by the database:
  amount_jod   numeric(12,3) not null default 0,
  line_count   integer not null default 0,
  primary key (quotation_id, area, category),
  foreign key (quotation_id, area)
    references public.quotation_areas (quotation_id, name)
    on delete cascade on update cascade
);

alter table public.quotation_areas enable row level security;
alter table public.quotation_area_categories enable row level security;
create policy "quote_areas_office" on public.quotation_areas
  using (public.is_office()) with check (public.is_office());
create policy "quote_area_categories_office" on public.quotation_area_categories
  using (public.is_office()) with check (public.is_office());
revoke all on table public.quotation_areas, public.quotation_area_categories from anon, authenticated;
grant select, insert, update, delete
  on table public.quotation_areas, public.quotation_area_categories to authenticated;

-- ---------------------------------------------------------------------------
-- 4. Guards: both tables change only while the quotation is a draft; the
--    amounts and the names that tie them to the lines are written by the
--    database only (transaction-local setting alloy.quote_area_writer, same
--    idea as alloy.quote_line_writer in Stage 20a).
-- ---------------------------------------------------------------------------
create function public.quotation_areas_guard()
  returns trigger
  language plpgsql
  set search_path to 'public'
as $function$
declare
  v_qid    uuid := case when tg_op = 'INSERT' then new.quotation_id else old.quotation_id end;
  v_status quote_status;
  v_code   text;
  v_writer boolean := coalesce(current_setting('alloy.quote_area_writer', true), '') = 'on';
begin
  if v_writer then
    return case when tg_op = 'DELETE' then old else new end;
  end if;
  if tg_op = 'UPDATE' and new.quotation_id is distinct from old.quotation_id then
    raise exception 'An area cannot be moved to another quotation.';
  end if;
  select q.status, q.code into v_status, v_code from quotations q where q.id = v_qid
  for no key update;
  -- Not found = the quotation itself is being deleted.
  if found and v_status <> 'draft' then
    raise exception 'Quotation % is % and its areas cannot be changed. Send it back to draft or make a revision.',
      v_code, v_status;
  end if;
  if tg_op = 'DELETE' then
    -- Removing an area that still has lines would only bring it back with its
    -- discount gone (20d review). Not found = the quotation is being deleted.
    if found and tg_table_name = 'quotation_areas' then
      if exists (select 1 from quotation_items i
                 where i.quotation_id = old.quotation_id
                   and btrim(coalesce(i.section, '')) = old.name) then
        raise exception 'Area "%" still has lines and cannot be removed.', old.name;
      end if;
    end if;
    return old;
  end if;

  if tg_table_name = 'quotation_areas' then
    if tg_op = 'INSERT' then
      new.name         := btrim(coalesce(new.name, ''));
      new.subtotal_jod := 0;  new.discount_jod := 0;  new.net_jod := 0;  new.line_count := 0;
    else
      if new.name is distinct from old.name then
        raise exception 'Rename an area with quotation_rename_area.';
      end if;
      new.subtotal_jod := old.subtotal_jod;  new.discount_jod := old.discount_jod;
      new.net_jod      := old.net_jod;       new.line_count   := old.line_count;
    end if;
  else
    if tg_op = 'INSERT' then
      new.area       := btrim(coalesce(new.area, ''));
      new.category   := btrim(new.category);
      new.amount_jod := 0;  new.line_count := 0;
    else
      if new.area is distinct from old.area or new.category is distinct from old.category then
        raise exception 'A category row cannot be renamed. Change the category on its lines.';
      end if;
      new.amount_jod := old.amount_jod;  new.line_count := old.line_count;
    end if;
  end if;
  return new;
end $function$;

create trigger trg_quote_areas_guard
  before insert or update or delete on public.quotation_areas
  for each row execute function public.quotation_areas_guard();
create trigger trg_quote_area_categories_guard
  before insert or update or delete on public.quotation_area_categories
  for each row execute function public.quotation_areas_guard();

-- A change to the lines, or one made by the app to an area or a category row
-- (a discount, a deleted row), makes the header work everything out again:
-- once per statement and per quotation (20d review: once per row made a large
-- import or revision many times slower). The database's own area writes do
-- not (no loop). quotation_import_items and revise_quotation hold it back
-- while they write (alloy.quote_touch_hold) and touch the header once at the end.
create function public.quotation_touch_stmt()
  returns trigger
  language plpgsql
  set search_path to 'public'
as $function$
begin
  if coalesce(current_setting('alloy.quote_touch_hold', true), '') = 'on' then
    return null;
  end if;
  if tg_table_name <> 'quotation_items'
     and coalesce(current_setting('alloy.quote_area_writer', true), '') = 'on' then
    return null;
  end if;
  update quotations set updated_at = now()
  where id in (select c.quotation_id from changed c);
  return null;
end $function$;

drop trigger trg_quote_items_touch on public.quotation_items;
drop function public.quotation_items_touch();

create trigger trg_quote_items_touch_ins after insert on public.quotation_items
  referencing new table as changed for each statement execute function public.quotation_touch_stmt();
create trigger trg_quote_items_touch_upd after update on public.quotation_items
  referencing new table as changed for each statement execute function public.quotation_touch_stmt();
create trigger trg_quote_items_touch_del after delete on public.quotation_items
  referencing old table as changed for each statement execute function public.quotation_touch_stmt();

create trigger trg_quote_areas_touch_ins after insert on public.quotation_areas
  referencing new table as changed for each statement execute function public.quotation_touch_stmt();
create trigger trg_quote_areas_touch_upd after update on public.quotation_areas
  referencing new table as changed for each statement execute function public.quotation_touch_stmt();
create trigger trg_quote_areas_touch_del after delete on public.quotation_areas
  referencing old table as changed for each statement execute function public.quotation_touch_stmt();

create trigger trg_quote_area_categories_touch_ins after insert on public.quotation_area_categories
  referencing new table as changed for each statement execute function public.quotation_touch_stmt();
create trigger trg_quote_area_categories_touch_upd after update on public.quotation_area_categories
  referencing new table as changed for each statement execute function public.quotation_touch_stmt();
create trigger trg_quote_area_categories_touch_del after delete on public.quotation_area_categories
  referencing old table as changed for each statement execute function public.quotation_touch_stmt();

-- ---------------------------------------------------------------------------
-- 5. Work out the areas of one quotation from its lines. Makes the missing
--    area and category rows (texts copied from quote_categories), then fills
--    the amounts. Changes nothing on the header. Safe to run at any time: it
--    only writes what the lines and the stored discounts already say.
-- ---------------------------------------------------------------------------
create function public.quotation_refresh_areas(p_quotation_id uuid)
  returns void
  language plpgsql
  set search_path to 'public'
as $function$
declare
  v_max integer;
begin
  -- Hold the quotation while its areas are worked out (20d review): a line
  -- written by another session at the same moment would otherwise leave an
  -- area amount behind the lines.
  perform 1 from quotations q where q.id = p_quotation_id for no key update;
  perform set_config('alloy.quote_area_writer', 'on', true);

  select coalesce(max(a.sort_order), 0) into v_max
  from quotation_areas a where a.quotation_id = p_quotation_id;

  insert into quotation_areas (quotation_id, name, sort_order)
  select p_quotation_id, s.name,
         least(v_max + row_number() over (order by s.first_sort, s.name), 1000000)::int
  from (select btrim(coalesce(i.section, '')) as name, min(i.sort_order) as first_sort
        from quotation_items i where i.quotation_id = p_quotation_id group by 1) s
  where not exists (select 1 from quotation_areas a
                    where a.quotation_id = p_quotation_id and a.name = s.name);

  insert into quotation_area_categories
    (quotation_id, area, category, category_ar, includes_en, includes_ar, sort_order)
  select p_quotation_id, k.area, k.category, c.name_ar, c.includes_en, c.includes_ar,
         coalesce(c.sort_order, 1000)
  from (select distinct btrim(coalesce(i.section, '')) as area, i.category
        from quotation_items i where i.quotation_id = p_quotation_id) k
  left join quote_categories c on lower(btrim(c.name_en)) = lower(k.category)
  where not exists (select 1 from quotation_area_categories r
                    where r.quotation_id = p_quotation_id and r.area = k.area and r.category = k.category);

  update quotation_areas a
  set subtotal_jod = x.sub,
      line_count   = x.n,
      discount_jod = x.disc,
      net_jod      = x.sub - x.disc
  from (select y.name, y.sub, y.n,
               case when y.discount_kind = 'percent'
                    then round(y.sub * y.discount_value / 100.0, 3)
                    else least(y.discount_value, y.sub) end as disc
        from (select a2.name, a2.discount_kind, a2.discount_value,
                     coalesce(sum(i.line_total_jod), 0) as sub, count(i.id)::int as n
              from quotation_areas a2
              left join quotation_items i
                on i.quotation_id = a2.quotation_id and btrim(coalesce(i.section, '')) = a2.name
              where a2.quotation_id = p_quotation_id
              group by a2.name, a2.discount_kind, a2.discount_value) y) x
  where a.quotation_id = p_quotation_id and a.name = x.name
    -- only the rows whose figures change (fewer row locks: 20d review)
    and (a.subtotal_jod, a.line_count, a.discount_jod, a.net_jod)
        is distinct from (x.sub, x.n, x.disc, x.sub - x.disc);

  update quotation_area_categories r
  set amount_jod = x.amount, line_count = x.n
  from (select r2.area, r2.category,
               coalesce(sum(i.line_total_jod), 0) as amount, count(i.id)::int as n
        from quotation_area_categories r2
        left join quotation_items i
          on i.quotation_id = r2.quotation_id
         and btrim(coalesce(i.section, '')) = r2.area and i.category = r2.category
        where r2.quotation_id = p_quotation_id
        group by r2.area, r2.category) x
  where r.quotation_id = p_quotation_id and r.area = x.area and r.category = x.category
    and (r.amount_jod, r.line_count) is distinct from (x.amount, x.n);

  perform set_config('alloy.quote_area_writer', 'off', true);
end $function$;

-- ---------------------------------------------------------------------------
-- 6. Header trigger (Stage 20a). Differences, all marked 20d:
--    payment terms defaulted and frozen; totals built from the area nets.
-- ---------------------------------------------------------------------------
create or replace function public.quotations_before_write()
  returns trigger
  language plpgsql
  set search_path to 'public'
as $function$
declare
  v_tax  numeric;
  v_days integer;
  v_pay_en text;                                 -- 20d
  v_pay_ar text;                                 -- 20d
  v_sub  numeric;
  v_area_disc numeric;                           -- 20d
  v_disc numeric;
  v_net  numeric;
  v_root_code text;
  v_root_of   uuid;
  v_rev       integer;
begin
  if tg_op = 'INSERT' then
    if new.status <> 'draft' then
      raise exception 'A new quotation starts as a draft.';
    end if;
    -- The number and the revision come from the database only, also on insert
    -- (20a review). trg_quote_code fires after this trigger (name order) and
    -- gives an original its next QUO number.
    if new.root_id is null then
      new.code     := null;
      new.revision := 1;
    else
      select q.code, q.root_id into v_root_code, v_root_of
      from quotations q where q.id = new.root_id
      for no key update;                       -- one revision at a time per family
      if not found or v_root_of is not null then
        raise exception 'A revision must point to the original quotation of its family.';
      end if;
      select max(q.revision) + 1 into v_rev
      from quotations q where q.id = new.root_id or q.root_id = new.root_id;
      new.revision := v_rev;
      new.code     := v_root_code || '-R' || v_rev;
    end if;
    if new.tax_pct is null or new.valid_until is null
       or new.payment_terms_en is null or new.payment_terms_ar is null then    -- 20d
      select s.quote_tax_pct, s.quote_validity_days,
             s.quote_payment_terms_en, s.quote_payment_terms_ar                -- 20d
        into v_tax, v_days, v_pay_en, v_pay_ar
      from pricing_settings s limit 1;
      if new.tax_pct is null then
        new.tax_pct := coalesce(v_tax, 16);
      end if;
      if new.valid_until is null then
        new.valid_until := new.issue_date + coalesce(v_days, 30);
      end if;
      if new.payment_terms_en is null then                                     -- 20d
        new.payment_terms_en := v_pay_en;
      end if;
      if new.payment_terms_ar is null then                                     -- 20d
        new.payment_terms_ar := v_pay_ar;
      end if;
    end if;
    if new.created_by is null then
      new.created_by := auth.uid();
    end if;
    new.sent_at    := null;
    new.decided_at := null;

  else
    -- never change, whatever the status
    if new.id         is distinct from old.id
    or new.created_at is distinct from old.created_at
    or new.code     is distinct from old.code
    or new.root_id  is distinct from old.root_id
    or new.revision is distinct from old.revision then
      raise exception 'The quotation number and revision cannot be changed.';
    end if;

    if new.status is distinct from old.status then
      if not ( (old.status = 'draft' and new.status = 'sent')
            or (old.status = 'sent'  and new.status in ('draft', 'approved', 'rejected', 'expired')) ) then
        raise exception 'A quotation cannot go from % to %.', old.status, new.status;
      end if;
      if new.status = 'sent'
         and not exists (select 1 from quotation_items i where i.quotation_id = new.id) then
        raise exception 'Quotation % has no lines and cannot be sent.', old.code;
      end if;
      if new.status = 'sent' then
        new.sent_at := now();  new.decided_at := null;
      elsif new.status = 'draft' then
        new.sent_at := null;   new.decided_at := null;
      else
        new.sent_at := old.sent_at;  new.decided_at := now();
      end if;
    else
      new.sent_at    := old.sent_at;
      new.decided_at := old.decided_at;
    end if;

    if old.status <> 'draft' then
      -- Frozen. Status, notes, validity date and the print choice may still change.
      if new.client_id      is distinct from old.client_id
      or new.project_id     is distinct from old.project_id
      or new.title          is distinct from old.title
      or new.issue_date     is distinct from old.issue_date
      or new.discount_kind  is distinct from old.discount_kind
      or new.discount_value is distinct from old.discount_value
      or new.tax_pct        is distinct from old.tax_pct
      or new.payment_terms_en is distinct from old.payment_terms_en            -- 20d
      or new.payment_terms_ar is distinct from old.payment_terms_ar            -- 20d
      or new.created_by     is distinct from old.created_by then
        raise exception 'Quotation % is % and cannot be changed. Send it back to draft or make a revision.',
          old.code, old.status;
      end if;
      new.subtotal_jod := old.subtotal_jod;
      new.discount_jod := old.discount_jod;
      new.tax_jod      := old.tax_jod;
      new.total_jod    := old.total_jod;
      new.area_discount_jod := old.area_discount_jod;                          -- 20d
      return new;
    end if;
  end if;

  -- Draft (or a draft being sent right now): the database works out the money.
  -- 20d: per area first (a new quotation has no lines yet, so nothing to do).
  if tg_op = 'UPDATE' then
    perform quotation_refresh_areas(new.id);
  end if;
  select coalesce(sum(a.net_jod), 0), coalesce(sum(a.discount_jod), 0)
    into v_sub, v_area_disc
  from quotation_areas a where a.quotation_id = new.id;

  v_disc := case when new.discount_kind = 'percent'
                 then round(v_sub * new.discount_value / 100.0, 3)
                 else least(new.discount_value, v_sub) end;
  v_net  := v_sub - v_disc;

  new.area_discount_jod := v_area_disc;                                        -- 20d
  new.subtotal_jod := v_sub;
  new.discount_jod := v_disc;
  new.tax_jod      := round(v_net * new.tax_pct / 100.0, 3);
  new.total_jod    := v_net + new.tax_jod;
  return new;
end $function$;

-- ---------------------------------------------------------------------------
-- 7. Line guard (Stage 20a + 20c): section and category are stored trimmed;
--    a blank category is 'Cabinets'. Only the marked block differs.
-- ---------------------------------------------------------------------------
create or replace function public.quotation_items_guard()
  returns trigger
  language plpgsql
  set search_path to 'public'
as $function$
declare
  v_qid    uuid := case when tg_op = 'INSERT' then new.quotation_id else old.quotation_id end;
  v_status quote_status;
  v_code   text;
  -- 'on' only inside quotation_add_product / quotation_import_items / revise_quotation
  v_writer boolean := coalesce(current_setting('alloy.quote_line_writer', true), '') = 'on';
begin
  if tg_op = 'UPDATE' and new.quotation_id is distinct from old.quotation_id then
    raise exception 'A line cannot be moved to another quotation.';
  end if;

  -- Lock the quotation row (20a review): otherwise another session could send
  -- it between this check and the line's commit, leaving a line on a sent
  -- quotation whose frozen totals do not include it.
  select q.status, q.code into v_status, v_code from quotations q where q.id = v_qid
  for no key update;
  -- Not found = the quotation itself is being deleted (its lines go with it;
  -- quotations_before_delete has already checked it is a draft).
  if found and v_status <> 'draft' then
    -- One thing may still happen to a frozen line: the standard size it was
    -- quoted from is deleted from the catalogue (size_id ON DELETE SET NULL).
    -- The line keeps its own size and price, so nothing quoted changes.
    if tg_op = 'UPDATE' and old.size_id is not null and new.size_id is null
       -- (line_total_jod is generated: not filled in yet on NEW in a BEFORE trigger)
       and (to_jsonb(new) - 'size_id' - 'line_total_jod')
         = (to_jsonb(old) - 'size_id' - 'line_total_jod') then
      return new;
    end if;
    raise exception 'Quotation % is % and its lines cannot be changed. Send it back to draft or make a revision.',
      v_code, v_status;
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;

  new.section  := nullif(btrim(new.section), '');                      -- 20d
  new.category := coalesce(nullif(btrim(new.category), ''), 'Cabinets'); -- 20d

  -- Where a line's price came from is recorded by the database only, so later
  -- margin reports can trust it (20a review). A line the app writes directly
  -- is a hand-typed line; on a catalogue line the app may change the price
  -- charged, qty, texts and size, never the catalogue facts.
  if not v_writer then
    if tg_op = 'INSERT' then
      new.price_source   := 'manual';
      new.product_id     := null;
      new.size_id        := null;
      new.list_price_jod := null;
      new.price_warning  := null;                -- 20c
    else
      new.price_source   := old.price_source;
      new.product_id     := old.product_id;
      new.list_price_jod := old.list_price_jod;
      if new.size_id is not null then
        new.size_id := old.size_id;          -- may only be cleared
      end if;
      if new.price_warning is not null then      -- 20c
        new.price_warning := old.price_warning;  -- may only be cleared
      end if;
      if old.price_source <> 'manual' then
        new.code          := old.code;
        new.unit_cost_jod := old.unit_cost_jod;
      end if;
    end if;
  end if;
  return new;
end $function$;

-- ---------------------------------------------------------------------------
-- 8. Rename an area of a draft: its lines, its discount and its texts follow.
--    '' (or null) is the area of the lines with no section.
-- ---------------------------------------------------------------------------
create function public.quotation_rename_area(p_quotation_id uuid, p_old text, p_new text)
  returns void
  language plpgsql
  set search_path to 'public'
as $function$
declare
  v_old    text := btrim(coalesce(p_old, ''));
  v_new    text := btrim(coalesce(p_new, ''));
  v_status quote_status;
  v_code   text;
begin
  select q.status, q.code into v_status, v_code from quotations q where q.id = p_quotation_id
  for no key update;
  if not found then
    raise exception 'Quotation not found.';
  end if;
  if v_status <> 'draft' then
    raise exception 'Quotation % is % and its areas cannot be changed. Send it back to draft or make a revision.',
      v_code, v_status;
  end if;
  if v_old = v_new then
    return;
  end if;
  if exists (select 1 from quotation_areas a where a.quotation_id = p_quotation_id and a.name = v_new)
     or exists (select 1 from quotation_items i
                where i.quotation_id = p_quotation_id and btrim(coalesce(i.section, '')) = v_new) then
    raise exception 'This quotation already has an area with that name.';
  end if;

  -- The area row first (its category rows follow through the foreign key),
  -- then the lines: their change makes the header work the totals out again.
  perform set_config('alloy.quote_area_writer', 'on', true);
  update quotation_areas set name = v_new
  where quotation_id = p_quotation_id and name = v_old;
  perform set_config('alloy.quote_area_writer', 'off', true);

  update quotation_items set section = nullif(v_new, '')
  where quotation_id = p_quotation_id and btrim(coalesce(section, '')) = v_old;
end $function$;

-- ---------------------------------------------------------------------------
-- 9. What each area comes to when it is printed on its own.
--    The discount on the whole quotation is shared between the areas in
--    proportion to their net (a percent discount is the same percent on each),
--    and so is the tax. Each figure is the rounded running total minus the
--    one before it, so no share is ever negative or larger than its area, and
--    the areas always add up exactly to the quotation's own discount, tax and
--    total (an area can differ by one fils from its own rounding). Read-only.
-- ---------------------------------------------------------------------------
create function public.quotation_area_totals(p_quotation_id uuid)
  returns table (
    area               text,
    name_ar            text,
    sort_order         integer,
    subtotal_jod       numeric,
    area_discount_jod  numeric,
    net_jod            numeric,
    share_discount_jod numeric,
    tax_jod            numeric,
    total_jod          numeric
  )
  language sql
  stable
  set search_path to 'public'
as $function$
  with q as (
    select subtotal_jod as sub, discount_jod as disc, tax_jod as tax
    from quotations where id = p_quotation_id
  ), a as (
    select x.name, x.name_ar, x.sort_order, x.subtotal_jod, x.discount_jod, x.net_jod,
           sum(x.net_jod) over w as cum
    from quotation_areas x
    where x.quotation_id = p_quotation_id and x.line_count > 0
    window w as (order by x.sort_order, x.name)
  ), s as (
    select a.*,
           case when q.sub > 0 then round(q.disc * a.cum / q.sub, 3) else 0 end as cum_share,
           case when q.sub - q.disc > 0
                then round(q.tax * (a.cum - round(q.disc * a.cum / q.sub, 3)) / (q.sub - q.disc), 3)
                else 0 end as cum_tax
    from a, q
  ), d as (
    select s.*,
           s.cum_share - coalesce(lag(s.cum_share) over w, 0) as share,
           s.cum_tax   - coalesce(lag(s.cum_tax)   over w, 0) as tax
    from s
    window w as (order by s.sort_order, s.name)
  )
  select d.name, d.name_ar, d.sort_order, d.subtotal_jod, d.discount_jod, d.net_jod,
         d.share, d.tax, d.net_jod - d.share + d.tax
  from d
  order by d.sort_order, d.name;
$function$;

-- ---------------------------------------------------------------------------
-- 10. Revision (Stage 20a + 20c) also copies the payment terms, each area's
--     discount and texts, and each line's category. Marked 20d.
-- ---------------------------------------------------------------------------
create or replace function public.revise_quotation(p_quotation_id uuid)
  returns uuid
  language plpgsql
  set search_path to 'public'
as $function$
declare
  src       quotations%rowtype;
  v_root    uuid;
  v_code    text;
  v_rev     integer;
  v_new     uuid;
  i         quotation_items%rowtype;
  v_item    uuid;
begin
  select * into src from quotations where id = p_quotation_id;
  if not found then
    raise exception 'Quotation not found.';
  end if;
  v_root := coalesce(src.root_id, src.id);

  -- one revision at a time per family
  select q.code into v_code from quotations q where q.id = v_root for update;
  select max(q.revision) + 1 into v_rev
  from quotations q where q.id = v_root or q.root_id = v_root;
  -- The lines and their parts are copied one line at a time: hold the source
  -- still meanwhile (an import or a line edit takes a conflicting lock on it).
  perform 1 from quotations q where q.id = p_quotation_id for share;

  insert into quotations
    (code, client_id, project_id, title, notes, discount_kind, discount_value,
     tax_pct, price_display, root_id, revision,
     payment_terms_en, payment_terms_ar)                                       -- 20d
  values
    (v_code || '-R' || v_rev, src.client_id, src.project_id, src.title, src.notes,
     src.discount_kind, src.discount_value, src.tax_pct, src.price_display,
     v_root, v_rev,
     src.payment_terms_en, src.payment_terms_ar)                               -- 20d
  returning id into v_new;

  perform set_config('alloy.quote_touch_hold', 'on', true);                   -- 20d
  -- 20d: areas (order, Arabic name, discount) and their texts, before the lines
  insert into quotation_areas (quotation_id, name, name_ar, sort_order, discount_kind, discount_value)
  select v_new, a.name, a.name_ar, a.sort_order, a.discount_kind, a.discount_value
  from quotation_areas a where a.quotation_id = p_quotation_id;
  insert into quotation_area_categories
    (quotation_id, area, category, category_ar, includes_en, includes_ar, sort_order)
  select v_new, r.area, r.category, r.category_ar, r.includes_en, r.includes_ar, r.sort_order
  from quotation_area_categories r where r.quotation_id = p_quotation_id;

  perform set_config('alloy.quote_line_writer', 'on', true);
  for i in select * from quotation_items q
           where q.quotation_id = p_quotation_id order by q.sort_order, q.id
  loop
    insert into quotation_items
      (quotation_id, product_id, size_id, section, item_no, code, description, description_ar,
       width_mm, height_mm, depth_mm, qty, unit_price_jod, list_price_jod, unit_cost_jod,
       price_source, price_warning, notes, sort_order, category)               -- 20d
    values
      (v_new, i.product_id, i.size_id, i.section, i.item_no, i.code, i.description,
       i.description_ar, i.width_mm, i.height_mm, i.depth_mm, i.qty, i.unit_price_jod,
       i.list_price_jod, i.unit_cost_jod, i.price_source, i.price_warning, i.notes, i.sort_order,
       i.category)                                                             -- 20d
    returning id into v_item;

    insert into quotation_item_parts
      (quotation_item_id, line_type, panel_id, part_name, width_mm, height_mm, depth_mm,
       banding_type_id, banded_length_m, component_id, qty, sort_order, part_role,
       cuts_json, cut_warning, pos_x_mm, pos_y_mm, pos_z_mm)
    select v_item, t.line_type, t.panel_id, t.part_name, t.width_mm, t.height_mm, t.depth_mm,
           t.banding_type_id, t.banded_length_m, t.component_id, t.qty, t.sort_order, t.part_role,
           t.cuts_json, t.cut_warning, t.pos_x_mm, t.pos_y_mm, t.pos_z_mm
    from quotation_item_parts t
    where t.quotation_item_id = i.id
    order by t.sort_order, t.id;
  end loop;
  perform set_config('alloy.quote_line_writer', 'off', true);
  perform set_config('alloy.quote_touch_hold', 'off', true);                  -- 20d
  update quotations set updated_at = now() where id = v_new;                  -- 20d: totals, once

  return v_new;
end $function$;

-- ---------------------------------------------------------------------------
-- 11. Import (Stage 20c): "replace" compares the section trimmed, like the
--     areas do; the header is worked out once at the end. Marked 20d.
--     Note: a replace that deletes lines still works the totals out once for
--     that delete (before the hold starts).
-- ---------------------------------------------------------------------------
create or replace function public.quotation_import_items(
  p_quotation_id    uuid,
  p_items           jsonb,
  p_section         text    default null,
  p_replace_section boolean default false
)
  returns setof public.quotation_items
  language plpgsql
  set search_path to 'public'
as $function$
declare
  v_status  quote_status;
  v_qcode   text;
  v_section text := nullif(btrim(p_section), '');
  v_sort    integer;
  r         record;
  o         jsonb;
  v_known   boolean;
  v_price   numeric;
  v_line    quotation_items%rowtype;
begin
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Nothing to import.';
  end if;
  if jsonb_array_length(p_items) > 500 then
    raise exception 'Too many items in one import (500 at most).';
  end if;

  select q.status, q.code into v_status, v_qcode
  from quotations q where q.id = p_quotation_id
  for no key update;
  if not found then
    raise exception 'Quotation not found.';
  end if;
  if v_status <> 'draft' then
    raise exception 'Quotation % is % and its lines cannot be changed. Send it back to draft or make a revision.',
      v_qcode, v_status;
  end if;

  if coalesce(p_replace_section, false) then
    -- never "replace" the lines that have no section (20c review): that would
    -- sweep away every typed and catalogue line of an unsectioned quotation
    if v_section is null then
      raise exception 'Name the section whose lines are to be replaced.';
    end if;
    delete from quotation_items i
    where i.quotation_id = p_quotation_id
      and btrim(coalesce(i.section, '')) = v_section;                         -- 20d: trimmed
  end if;

  perform set_config('alloy.quote_touch_hold', 'on', true);                   -- 20d

  select coalesce(max(i.sort_order), 0) into v_sort
  from quotation_items i where i.quotation_id = p_quotation_id;

  for r in select t.j, t.ord from jsonb_array_elements(p_items) with ordinality as t(j, ord)
           order by t.ord
  loop
    o := quote_resolve_item(r.j);
    v_known := (o->>'status') in ('standard', 'parts');
    v_price := coalesce((o->>'list_price_jod')::numeric, 0);
    v_sort  := v_sort + 1;

    perform set_config('alloy.quote_line_writer', 'on', true);
    insert into quotation_items
      (quotation_id, product_id, size_id, section, item_no, code, description, description_ar,
       width_mm, height_mm, depth_mm, qty, unit_price_jod, list_price_jod, unit_cost_jod,
       price_source, price_warning, sort_order)
    values
      (p_quotation_id, (o->>'product_id')::uuid, (o->>'size_id')::uuid, v_section,
       o->>'item_no', o->>'code',
       case when v_known then o->>'name_en'
            else coalesce(nullif(concat_ws(' ', o->>'code', o->>'description'), ''), 'Unnamed item') end,
       o->>'name_ar',
       nullif((o->>'width_mm')::numeric, 0), nullif((o->>'height_mm')::numeric, 0),
       nullif((o->>'depth_mm')::numeric, 0),
       1, v_price,
       case when v_known then v_price end,
       (o->>'unit_cost_jod')::numeric,
       case when v_known then o->>'status' else 'manual' end,
       o->>'warning', v_sort)
    returning * into v_line;

    if o->>'status' = 'parts' then
      insert into quotation_item_parts
        (quotation_item_id, line_type, panel_id, part_name, width_mm, height_mm, depth_mm,
         banding_type_id, banded_length_m, component_id, qty, sort_order, part_role,
         cuts_json, cut_warning, pos_x_mm, pos_y_mm, pos_z_mm)
      select v_line.id, x.line_type, x.panel_id, x.part_name, x.width_mm, x.height_mm, x.depth_mm,
             x.banding_type_id, coalesce(x.banded_length_m, 0), x.component_id,
             coalesce(x.qty, 1), coalesce(x.sort_order, 0), x.part_role,
             nullif(x.cuts_json, 'null'::jsonb), x.cut_warning, x.pos_x_mm, x.pos_y_mm, x.pos_z_mm
      from jsonb_to_recordset(o->'parts') as x(
             line_type text, panel_id uuid, part_name text, width_mm numeric, height_mm numeric,
             depth_mm numeric, banding_type_id uuid, banded_length_m numeric, component_id uuid,
             qty numeric, sort_order integer, part_role text, cuts_json jsonb, cut_warning text,
             pos_x_mm numeric, pos_y_mm numeric, pos_z_mm numeric);
    end if;
    perform set_config('alloy.quote_line_writer', 'off', true);

    return next v_line;
  end loop;

  perform set_config('alloy.quote_touch_hold', 'off', true);                  -- 20d
  update quotations set updated_at = now() where id = p_quotation_id;         -- 20d: totals, once
end $function$;

-- ---------------------------------------------------------------------------
-- 12. Existing quotations: store their sections trimmed (the money does not
--     change, so the line guard is switched off for this one statement: it
--     would refuse a sent quotation), then make their area and category rows.
--     No header is touched, so no total moves (check A0/A1).
-- ---------------------------------------------------------------------------
alter table public.quotation_items disable trigger user;
update public.quotation_items set section = nullif(btrim(section), '')
where section is distinct from nullif(btrim(section), '');
alter table public.quotation_items enable trigger user;

select public.quotation_refresh_areas(q.id) from public.quotations q;

-- ---------------------------------------------------------------------------
-- 13. Rights (everything runs with the caller's rights: the office-only row
--     policies apply inside the functions too)
-- ---------------------------------------------------------------------------
revoke all on function public.quotation_areas_guard()             from public, anon, authenticated;
revoke all on function public.quotation_touch_stmt()              from public, anon, authenticated;
revoke all on function public.quotation_refresh_areas(uuid)       from public, anon;
revoke all on function public.quotation_rename_area(uuid, text, text) from public, anon;
revoke all on function public.quotation_area_totals(uuid)         from public, anon;
grant execute on function public.quotation_refresh_areas(uuid)    to authenticated;
grant execute on function public.quotation_rename_area(uuid, text, text) to authenticated;
grant execute on function public.quotation_area_totals(uuid)      to authenticated;
