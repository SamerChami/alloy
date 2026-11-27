-- Stage 21a — Countertops priced by the linear metre
--
-- Samer's rules (27 Nov 2026):
--   * a countertop is priced by the LINEAR METRE = area in m2 / 0.6 m
--     (a cabinet 900 wide x 580 deep takes a top 900 x 600, the top standing
--     20 mm proud at the front: 0.9 x 0.6 / 0.6 = 0.9 m)
--   * which cabinets take a top is a switch on each model in the library and
--     on each quoted cabinet (appliance gaps and fillers are drawn as items,
--     so they are cabinets here)
--   * other parts in the same material are worked out the same way:
--     upstand / wall cladding, waterfall sides, plinth, table tops
--   * ONE price per metre for the material; each part has its own amount
--   * each part's metres are rounded UP to 2 decimals (no half-metre rounding)
--   * the 20 mm overhang and the 0.6 m depth are settings
--   * a material is stored with its size, cost and retail price, priced per
--     linear metre, per m2 or per sheet (sheets never show on a quotation)
--   * cut-outs are in the metre price or charged per piece, per supplier
--
-- How it is stored:
--   countertop_materials            the library
--   quotation_countertops           one per quotation + area: the material and
--                                   its prices AS QUOTED, overhang, depth
--   quotation_countertop_parts      its parts; "top" is worked out from the
--                                   area's cabinets, the others are typed
--   For every part the database writes ONE quotation line in category
--   'Countertop' (qty = metres, unit price = price per metre). So area
--   totals, discounts, tax, margin and the printed category amount need no
--   new rule. Those lines cannot be changed by hand.
--   A countertop lives only while its area has other lines (cabinets): when
--   the last one goes, the countertop and its lines go with it.

-- ---------------------------------------------------------------------------
-- 1. Settings
-- ---------------------------------------------------------------------------
alter table public.pricing_settings
  add column countertop_overhang_mm        numeric(6,1) not null default 20
    check (countertop_overhang_mm >= 0 and countertop_overhang_mm <= 500),
  add column countertop_depth_mm           numeric(6,1) not null default 600
    check (countertop_depth_mm >= 100 and countertop_depth_mm <= 2000),
  add column countertop_cladding_height_mm numeric(6,1) not null default 570
    check (countertop_cladding_height_mm > 0),
  add column countertop_upstand_height_mm  numeric(6,1) not null default 60
    check (countertop_upstand_height_mm > 0);

-- ---------------------------------------------------------------------------
-- 2. The materials library (money: office only)
-- ---------------------------------------------------------------------------
create table public.countertop_materials (
  id               uuid primary key default gen_random_uuid(),
  name_en          text not null check (btrim(name_en) <> ''),
  name_ar          text,
  supplier_id      uuid references public.suppliers(id) on delete set null,
  length_mm        numeric(10,1) check (length_mm > 0),
  width_mm         numeric(10,1) check (width_mm > 0),
  thickness_mm     numeric(6,1)  check (thickness_mm > 0),
  -- how the supplier prices it: per linear metre, per m2, or per sheet
  price_unit       text not null default 'lm' check (price_unit in ('lm', 'm2', 'sheet')),
  cost_jod         numeric(12,3) not null default 0 check (cost_jod >= 0),    -- per price_unit
  price_jod        numeric(12,3) not null default 0 check (price_jod >= 0),   -- retail, per price_unit
  -- a cut-out (sink, hob): 0 when it is in the metre price
  cutout_cost_jod  numeric(12,3) not null default 0 check (cutout_cost_jod >= 0),
  cutout_price_jod numeric(12,3) not null default 0 check (cutout_price_jod >= 0),
  notes            text,
  is_active        boolean not null default true,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  constraint countertop_materials_sheet_needs_size
    check (price_unit <> 'sheet' or (length_mm is not null and width_mm is not null))
);
create trigger trg_countertop_materials_updated
  before update on public.countertop_materials
  for each row execute function public.set_updated_at();

alter table public.countertop_materials enable row level security;
create policy "countertop_materials_office" on public.countertop_materials
  using (public.is_office()) with check (public.is_office());
revoke all on table public.countertop_materials from anon, authenticated;
grant select, insert, update, delete on table public.countertop_materials to authenticated;

-- A price per linear metre from a price per lm / m2 / sheet.
--   lm:    as it is
--   m2:    x depth (0.6 m of depth per metre of run)
--   sheet: / (sheet area / depth) = the metres one sheet gives
create function public.countertop_per_metre(
  p_amount numeric, p_unit text, p_length_mm numeric, p_width_mm numeric, p_depth_mm numeric
)
  returns numeric
  language sql
  immutable
as $function$
  select round(case p_unit
    when 'lm'    then p_amount
    when 'm2'    then p_amount * p_depth_mm / 1000.0
    when 'sheet' then p_amount * (p_depth_mm * 1000.0) / nullif(p_length_mm * p_width_mm, 0)
  end, 3);
$function$;

-- ---------------------------------------------------------------------------
-- 3. The switch: on a model, and on a quoted line
-- ---------------------------------------------------------------------------
alter table public.products
  add column takes_countertop boolean not null default false;

alter table public.quotation_items
  add column has_countertop boolean not null default false;

alter table public.quotation_items
  drop constraint quotation_items_price_source_check,
  add constraint quotation_items_price_source_check
    check (price_source in ('standard', 'catalogue', 'parts', 'manual', 'countertop'));

-- ---------------------------------------------------------------------------
-- 4. An area's countertop and its parts
-- ---------------------------------------------------------------------------
create table public.quotation_countertops (
  id                    uuid primary key default gen_random_uuid(),
  quotation_id          uuid not null,
  area                  text not null default '',
  material_id           uuid not null references public.countertop_materials(id) on delete restrict,
  -- as quoted (later changes in the library never change a quotation):
  material_name_en      text not null,
  material_name_ar      text,
  list_price_per_m_jod  numeric(12,3) not null check (list_price_per_m_jod >= 0),
  price_per_m_jod       numeric(12,3) not null check (price_per_m_jod >= 0),   -- the price charged
  cost_per_m_jod        numeric(12,3) not null check (cost_per_m_jod >= 0),
  list_cutout_price_jod numeric(12,3) not null default 0 check (list_cutout_price_jod >= 0),
  cutout_price_jod      numeric(12,3) not null default 0 check (cutout_price_jod >= 0),
  cutout_cost_jod       numeric(12,3) not null default 0 check (cutout_cost_jod >= 0),
  overhang_mm           numeric(6,1) not null check (overhang_mm >= 0 and overhang_mm <= 500),
  depth_mm              numeric(6,1) not null check (depth_mm >= 100 and depth_mm <= 2000),
  -- worked out by the database: total width of the cabinets that take a top
  run_mm                numeric(12,1) not null default 0,
  unique (quotation_id, area),
  foreign key (quotation_id, area)
    references public.quotation_areas (quotation_id, name)
    on delete cascade on update cascade
);

create table public.quotation_countertop_parts (
  id            uuid primary key default gen_random_uuid(),
  -- deferred: deleting a draft whose parts were written in the same transaction
  -- must not trip over the cascade (21a review)
  countertop_id uuid not null references public.quotation_countertops(id) on delete cascade
                deferrable initially deferred,
  -- top = worked out from the area's cabinets; cutout = pieces x price;
  -- the others = length x width x qty
  kind          text not null
    check (kind in ('top', 'upstand', 'cladding', 'waterfall', 'plinth', 'table', 'other', 'cutout')),
  label_en      text,
  label_ar      text,
  length_mm     numeric(10,1) check (length_mm >= 0),
  width_mm      numeric(10,1) check (width_mm >= 0),
  qty           numeric(8,2) not null default 1 check (qty >= 0),
  sort_order    integer not null default 0 check (sort_order between 0 and 100000),
  -- worked out by the database:
  metres        numeric(12,2),               -- null for cut-outs
  amount_jod    numeric(12,3) not null default 0,
  item_id       uuid references public.quotation_items(id) on delete set null
);
create unique index quotation_countertop_parts_one_top
  on public.quotation_countertop_parts (countertop_id) where kind = 'top';
create index idx_quote_countertop_parts_block on public.quotation_countertop_parts (countertop_id);
create index idx_quote_countertop_parts_item on public.quotation_countertop_parts (item_id)
  where item_id is not null;
create index idx_quote_countertops_material on public.quotation_countertops (material_id);

alter table public.quotation_countertops enable row level security;
alter table public.quotation_countertop_parts enable row level security;
create policy "quote_countertops_office" on public.quotation_countertops
  using (public.is_office()) with check (public.is_office());
create policy "quote_countertop_parts_office" on public.quotation_countertop_parts
  using (public.is_office()) with check (public.is_office());
revoke all on table public.quotation_countertops, public.quotation_countertop_parts from anon, authenticated;
-- insert is granted for quotation_set_countertop and revise_quotation, which run with
-- the caller's rights; the guard refuses an insert typed by hand (21a review)
grant select, insert, update, delete on table public.quotation_countertops to authenticated;
grant select, insert, update, delete on table public.quotation_countertop_parts to authenticated;

-- ---------------------------------------------------------------------------
-- 5. Guards. Draft only. Catalogue facts and worked-out figures are written by
--    the database only (transaction-local setting alloy.quote_countertop_writer;
--    the area writer is accepted too, for an area rename or removal).
--    The app may change: on a countertop, the overhang and the prices charged;
--    on a part, its label, sizes, qty and order.
-- ---------------------------------------------------------------------------
create function public.quotation_countertops_guard()
  returns trigger
  language plpgsql
  set search_path to 'public'
as $function$
declare
  v_writer boolean := coalesce(current_setting('alloy.quote_countertop_writer', true), '') = 'on'
                   or coalesce(current_setting('alloy.quote_area_writer', true), '') = 'on';
  v_qid    uuid;
  v_status quote_status;
  v_code   text;
  v_block  boolean := true;
begin
  if v_writer then
    return case when tg_op = 'DELETE' then old else new end;
  end if;

  if tg_table_name = 'quotation_countertops' then
    v_qid := case when tg_op = 'INSERT' then new.quotation_id else old.quotation_id end;
  else
    select c.quotation_id into v_qid from quotation_countertops c
    where c.id = case when tg_op = 'INSERT' then new.countertop_id else old.countertop_id end;
    v_block := found;          -- not found on delete = the countertop itself is being removed
  end if;
  select q.status, q.code into v_status, v_code from quotations q where q.id = v_qid
  for no key update;
  -- Not found = the quotation (or the countertop) is being deleted.
  if found and v_status <> 'draft' then
    raise exception 'Quotation % is % and its countertops cannot be changed. Send it back to draft or make a revision.',
      v_code, v_status;
  end if;

  if tg_table_name = 'quotation_countertops' then
    if tg_op = 'INSERT' then
      raise exception 'Give an area its countertop with quotation_set_countertop.';
    elsif tg_op = 'DELETE' then
      return old;
    end if;
    -- only the overhang and the prices charged
    new.id := old.id;  new.quotation_id := old.quotation_id;  new.area := old.area;
    new.material_id := old.material_id;
    new.material_name_en := old.material_name_en;  new.material_name_ar := old.material_name_ar;
    new.list_price_per_m_jod := old.list_price_per_m_jod;  new.cost_per_m_jod := old.cost_per_m_jod;
    new.list_cutout_price_jod := old.list_cutout_price_jod;  new.cutout_cost_jod := old.cutout_cost_jod;
    new.depth_mm := old.depth_mm;  new.run_mm := old.run_mm;
    return new;
  end if;

  -- a part
  if tg_op = 'DELETE' then
    if v_block and old.kind = 'top' then
      raise exception 'The work surface is worked out from the cabinets and cannot be removed. Remove the countertop instead.';
    end if;
    return old;
  end if;
  if tg_op = 'INSERT' then
    if new.kind = 'top' then
      raise exception 'The work surface is added with the countertop itself.';
    end if;
    new.metres := null;  new.amount_jod := 0;  new.item_id := null;
  else
    new.id := old.id;  new.countertop_id := old.countertop_id;  new.kind := old.kind;
    new.metres := old.metres;  new.amount_jod := old.amount_jod;
    if new.item_id is not null then
      new.item_id := old.item_id;        -- may only be cleared (its line was deleted)
    end if;
  end if;
  return new;
end $function$;

create trigger trg_quote_countertops_guard
  before insert or update or delete on public.quotation_countertops
  for each row execute function public.quotation_countertops_guard();
create trigger trg_quote_countertop_parts_guard
  before insert or update or delete on public.quotation_countertop_parts
  for each row execute function public.quotation_countertops_guard();

-- Standard names of the parts (a blank label gets them; they can be changed).
create function public.quotation_countertop_part_labels()
  returns trigger
  language plpgsql
  set search_path to 'public'
as $function$
begin
  if nullif(btrim(new.label_en), '') is null then
    new.label_en := case new.kind
      when 'top' then 'Work surface'    when 'upstand' then 'Upstand'
      when 'cladding' then 'Wall cladding' when 'waterfall' then 'Waterfall side'
      when 'plinth' then 'Plinth'       when 'table' then 'Table top'
      when 'cutout' then 'Cut-outs'     else 'Other' end;
  end if;
  if nullif(btrim(new.label_ar), '') is null then
    new.label_ar := case new.kind
      when 'top' then 'سطح العمل'       when 'upstand' then 'وزرة جدارية'
      when 'cladding' then 'تكسية الجدار' when 'waterfall' then 'جانب شلالي'
      when 'plinth' then 'وزرة سفلية'    when 'table' then 'سطح طاولة'
      when 'cutout' then 'فتحات'         else 'أخرى' end;
  end if;
  return new;
end $function$;
-- (name order: runs after the guard)
create trigger trg_quote_countertop_parts_labels
  before insert or update on public.quotation_countertop_parts
  for each row execute function public.quotation_countertop_part_labels();

-- A change made by the app makes the header work everything out again (once
-- per statement). The database's own writes do not.
create function public.quotation_countertops_touch()
  returns trigger
  language plpgsql
  set search_path to 'public'
as $function$
begin
  if coalesce(current_setting('alloy.quote_touch_hold', true), '') = 'on'
     or coalesce(current_setting('alloy.quote_countertop_writer', true), '') = 'on'
     or coalesce(current_setting('alloy.quote_area_writer', true), '') = 'on' then
    return null;
  end if;
  if tg_table_name = 'quotation_countertops' then
    update quotations set updated_at = now()
    where id in (select c.quotation_id from changed c);
  else
    update quotations set updated_at = now()
    where id in (select b.quotation_id from changed c
                 join quotation_countertops b on b.id = c.countertop_id);
  end if;
  return null;
end $function$;

create trigger trg_quote_countertops_touch_ins after insert on public.quotation_countertops
  referencing new table as changed for each statement execute function public.quotation_countertops_touch();
create trigger trg_quote_countertops_touch_upd after update on public.quotation_countertops
  referencing new table as changed for each statement execute function public.quotation_countertops_touch();
create trigger trg_quote_countertops_touch_del after delete on public.quotation_countertops
  referencing old table as changed for each statement execute function public.quotation_countertops_touch();
create trigger trg_quote_countertop_parts_touch_ins after insert on public.quotation_countertop_parts
  referencing new table as changed for each statement execute function public.quotation_countertops_touch();
create trigger trg_quote_countertop_parts_touch_upd after update on public.quotation_countertop_parts
  referencing new table as changed for each statement execute function public.quotation_countertops_touch();
create trigger trg_quote_countertop_parts_touch_del after delete on public.quotation_countertop_parts
  referencing old table as changed for each statement execute function public.quotation_countertops_touch();

-- ---------------------------------------------------------------------------
-- 6. Work out the countertops of one DRAFT quotation and write their lines.
--      top    = sum over the area's cabinets that take a top of
--               qty x width x (depth + overhang)
--      others = length x width x qty
--      metres = that area in mm2 / 10^6 / (depth setting in m), rounded UP to 0.01
--      amount = metres x price per metre          (cut-outs: pieces x price)
--    One line per part with something to charge; a part at zero has no line.
--    Does nothing on a quotation that is not a draft.
-- ---------------------------------------------------------------------------
create function public.quotation_refresh_countertops(p_quotation_id uuid)
  returns void
  language plpgsql
  set search_path to 'public'
as $function$
declare
  v_status quote_status;
  v_hold   text := coalesce(current_setting('alloy.quote_touch_hold', true), '');
  v_lw     text := coalesce(current_setting('alloy.quote_line_writer', true), '');
  b        quotation_countertops%rowtype;
  p        quotation_countertop_parts%rowtype;
  v_run    numeric;
  v_top    numeric;
  v_mm2    numeric;
  v_m      numeric;
  v_qty    numeric;
  v_price  numeric;
  v_list   numeric;
  v_cost   numeric;
  v_item   uuid;
begin
  if not exists (select 1 from quotation_countertops c where c.quotation_id = p_quotation_id)
     and not exists (select 1 from quotation_items i
                     where i.quotation_id = p_quotation_id and i.price_source = 'countertop') then
    return;                                    -- nothing to do: most quotations
  end if;
  select q.status into v_status from quotations q where q.id = p_quotation_id
  for no key update;
  if not found or v_status <> 'draft' then
    return;
  end if;

  perform set_config('alloy.quote_touch_hold', 'on', true);
  perform set_config('alloy.quote_countertop_writer', 'on', true);
  perform set_config('alloy.quote_line_writer', 'on', true);

  -- An area left with nothing but its countertop lines has lost its cabinets:
  -- its countertop goes (21a review). Its lines are swept up below, and the
  -- area itself is then removed as empty by quotation_refresh_areas.
  delete from quotation_countertops c
  where c.quotation_id = p_quotation_id
    and not exists (select 1 from quotation_items i
                    where i.quotation_id = p_quotation_id
                      and btrim(coalesce(i.section, '')) = c.area
                      and i.price_source <> 'countertop');

  for b in select * from quotation_countertops c where c.quotation_id = p_quotation_id order by c.area
  loop
    select coalesce(sum(i.qty * i.width_mm), 0),
           coalesce(sum(i.qty * i.width_mm * (i.depth_mm + b.overhang_mm)), 0)
      into v_run, v_top
    from quotation_items i
    where i.quotation_id = p_quotation_id
      and btrim(coalesce(i.section, '')) = b.area
      and i.has_countertop and i.price_source <> 'countertop'
      and i.width_mm is not null and i.depth_mm is not null;
    update quotation_countertops set run_mm = v_run
    where id = b.id and run_mm is distinct from v_run;

    for p in select * from quotation_countertop_parts t where t.countertop_id = b.id
             order by t.sort_order, t.id
    loop
      if p.kind = 'cutout' then
        v_m := null;  v_qty := round(p.qty, 2);
        v_price := b.cutout_price_jod;  v_list := b.list_cutout_price_jod;  v_cost := b.cutout_cost_jod;
      else
        v_mm2 := case when p.kind = 'top' then v_top
                      else coalesce(p.length_mm, 0) * coalesce(p.width_mm, 0) * p.qty end;
        v_m   := ceil(v_mm2 / (b.depth_mm * 10.0)) / 100.0;       -- up to 0.01 m
        v_qty := v_m;
        v_price := b.price_per_m_jod;  v_list := b.list_price_per_m_jod;  v_cost := b.cost_per_m_jod;
      end if;

      v_item := p.item_id;
      if v_item is not null
         and not exists (select 1 from quotation_items i where i.id = v_item) then
        v_item := null;
      end if;
      if v_qty > 0 then
        if v_item is not null then
          update quotation_items i
          set section = nullif(b.area, ''), category = 'Countertop',
              description = p.label_en, description_ar = p.label_ar,
              qty = v_qty, unit_price_jod = v_price, list_price_jod = v_list, unit_cost_jod = v_cost,
              sort_order = 1000000 + p.sort_order
          where i.id = v_item
            and (i.section, i.category, i.description, i.description_ar, i.qty, i.unit_price_jod,
                 i.list_price_jod, i.unit_cost_jod, i.sort_order)
                is distinct from
                (nullif(b.area, ''), 'Countertop', p.label_en, p.label_ar, v_qty, v_price,
                 v_list, v_cost, 1000000 + p.sort_order);
        else
          insert into quotation_items
            (quotation_id, section, category, description, description_ar, qty, unit_price_jod,
             list_price_jod, unit_cost_jod, price_source, sort_order)
          values
            (p_quotation_id, nullif(b.area, ''), 'Countertop', p.label_en, p.label_ar, v_qty, v_price,
             v_list, v_cost, 'countertop', 1000000 + p.sort_order)
          returning id into v_item;
        end if;
      elsif v_item is not null then
        delete from quotation_items i where i.id = v_item;
        v_item := null;
      end if;

      update quotation_countertop_parts t
      set metres = v_m, amount_jod = round(v_qty * v_price, 3), item_id = v_item
      where t.id = p.id
        and (t.metres, t.amount_jod, t.item_id) is distinct from (v_m, round(v_qty * v_price, 3), v_item);
    end loop;
  end loop;

  -- a countertop line whose part is gone (part or countertop removed, or the
  -- line of another area's removed countertop)
  delete from quotation_items i
  where i.quotation_id = p_quotation_id and i.price_source = 'countertop'
    and not exists (select 1 from quotation_countertop_parts t where t.item_id = i.id);

  perform set_config('alloy.quote_line_writer', case when v_lw = 'on' then 'on' else 'off' end, true);
  perform set_config('alloy.quote_countertop_writer', 'off', true);
  perform set_config('alloy.quote_touch_hold', case when v_hold = 'on' then 'on' else 'off' end, true);
end $function$;

-- ---------------------------------------------------------------------------
-- 7. Give an area of a draft its countertop, or change its material.
--    The database copies the material's name and works out its price and cost
--    per metre from the library and the settings (the app never sends a price).
--    A new countertop starts with its work surface; changing the material
--    keeps the parts and takes the new material's prices.
-- ---------------------------------------------------------------------------
create function public.quotation_set_countertop(
  p_quotation_id uuid, p_area text, p_material_id uuid
)
  returns uuid
  language plpgsql
  set search_path to 'public'
as $function$
declare
  v_area   text := btrim(coalesce(p_area, ''));
  v_status quote_status;
  v_code   text;
  m        countertop_materials%rowtype;
  v_over   numeric;
  v_depth  numeric;
  v_price  numeric;
  v_cost   numeric;
  v_id     uuid;
begin
  select q.status, q.code into v_status, v_code from quotations q where q.id = p_quotation_id
  for no key update;
  if not found then
    raise exception 'Quotation not found.';
  end if;
  if v_status <> 'draft' then
    raise exception 'Quotation % is % and its countertops cannot be changed. Send it back to draft or make a revision.',
      v_code, v_status;
  end if;
  if not exists (select 1 from quotation_items i
                 where i.quotation_id = p_quotation_id
                   and btrim(coalesce(i.section, '')) = v_area
                   and i.price_source <> 'countertop')
     or not exists (select 1 from quotation_areas a
                    where a.quotation_id = p_quotation_id and a.name = v_area) then
    raise exception 'This quotation has no such area. Add its cabinets first.';
  end if;
  select * into m from countertop_materials where id = p_material_id;
  if not found then
    raise exception 'Countertop material not found.';
  end if;
  if not m.is_active then
    raise exception '% is deactivated and cannot be quoted.', m.name_en;
  end if;

  select c.id, c.depth_mm into v_id, v_depth from quotation_countertops c
  where c.quotation_id = p_quotation_id and c.area = v_area;
  if v_id is null then
    select s.countertop_overhang_mm, s.countertop_depth_mm into v_over, v_depth
    from pricing_settings s limit 1;
    v_over  := coalesce(v_over, 20);
    v_depth := coalesce(v_depth, 600);
  end if;
  v_price := countertop_per_metre(m.price_jod, m.price_unit, m.length_mm, m.width_mm, v_depth);
  v_cost  := countertop_per_metre(m.cost_jod,  m.price_unit, m.length_mm, m.width_mm, v_depth);

  perform set_config('alloy.quote_countertop_writer', 'on', true);
  if v_id is null then
    insert into quotation_countertops
      (quotation_id, area, material_id, material_name_en, material_name_ar,
       list_price_per_m_jod, price_per_m_jod, cost_per_m_jod,
       list_cutout_price_jod, cutout_price_jod, cutout_cost_jod, overhang_mm, depth_mm)
    values
      (p_quotation_id, v_area, m.id, m.name_en, m.name_ar,
       v_price, v_price, v_cost,
       m.cutout_price_jod, m.cutout_price_jod, m.cutout_cost_jod, v_over, v_depth)
    returning id into v_id;
    insert into quotation_countertop_parts (countertop_id, kind, sort_order) values (v_id, 'top', 0);
  else
    update quotation_countertops
    set material_id = m.id, material_name_en = m.name_en, material_name_ar = m.name_ar,
        list_price_per_m_jod = v_price, price_per_m_jod = v_price, cost_per_m_jod = v_cost,
        list_cutout_price_jod = m.cutout_price_jod, cutout_price_jod = m.cutout_price_jod,
        cutout_cost_jod = m.cutout_cost_jod
    where id = v_id;
  end if;
  perform set_config('alloy.quote_countertop_writer', 'off', true);

  update quotations set updated_at = now() where id = p_quotation_id;   -- lines and totals
  return v_id;
end $function$;

-- ---------------------------------------------------------------------------
-- 8. Header trigger (20a + 20d): the countertops are worked out first.
--    One added line, marked 21a.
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
    perform quotation_refresh_countertops(new.id);                             -- 21a: before the areas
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
-- 9. Line guard (20a + 20c + 20d): a countertop line cannot be changed by
--    hand and never counts as a cabinet. Two marked blocks.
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

  -- 21a: a countertop line is written by the database from its area's
  -- countertop (quotation_refresh_countertops). The app may delete it (it is
  -- made again) but not change it.
  if not v_writer and tg_op = 'UPDATE' and old.price_source = 'countertop' then
    raise exception 'This line is worked out from the countertop of its area. Change the countertop instead.';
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
  if new.price_source = 'countertop' then                               -- 21a
    new.has_countertop := false;         -- a countertop line never counts as a cabinet
  end if;
  return new;
end $function$;

-- ---------------------------------------------------------------------------
-- 10. Adding from the catalogue and the SketchUp import copy the model's
--     "takes a countertop" switch onto the line. Marked 21a.
-- ---------------------------------------------------------------------------
create or replace function public.quotation_add_product(
  p_quotation_id uuid,
  p_product_id   uuid,
  p_size_id      uuid    default null,
  p_qty          numeric default 1,
  p_section      text    default null
)
  returns public.quotation_items
  language plpgsql
  set search_path to 'public'
as $function$
declare
  p      products%rowtype;
  s      product_sizes%rowtype;
  b      record;
  v_w    numeric;  v_h numeric;  v_d numeric;
  v_list numeric;  v_cost numeric;
  v_src  text;
  v_sort integer;
  r      quotation_items%rowtype;
begin
  select * into p from products where id = p_product_id;
  if not found then
    raise exception 'Catalogue item not found.';
  end if;
  if not p.is_active then
    raise exception '% is deactivated and cannot be quoted.', p.name_en;
  end if;

  if p_size_id is not null then
    select * into s from product_sizes where id = p_size_id and product_id = p_product_id;
    if not found then
      raise exception 'That standard size does not belong to %.', p.name_en;
    end if;
    v_w := s.width_mm;  v_h := s.height_mm;  v_d := s.depth_mm;
    v_list := s.price_jod;
    v_src  := 'standard';
    select * into b from price_bom(p_product_id, p_size_id);
    v_cost := case when b.line_count > 0 then b.base + coalesce(p.labor_jod, 0) end;
  else
    v_w := round(p.width_mm);  v_h := round(p.height_mm);  v_d := round(p.depth_mm);
    v_list := p.unit_price_jod;
    v_src  := 'catalogue';
    if p.item_kind = 'product' then
      select * into b from price_bom(p_product_id, null);
      v_cost := case when b.line_count > 0 then b.base + coalesce(p.labor_jod, 0) end;
    else
      v_cost := p.cost_jod;
    end if;
  end if;

  select coalesce(max(i.sort_order), 0) + 1 into v_sort
  from quotation_items i where i.quotation_id = p_quotation_id
    and i.price_source <> 'countertop';                                        -- 21a

  perform set_config('alloy.quote_line_writer', 'on', true);
  insert into quotation_items
    (quotation_id, product_id, size_id, section, code, description, description_ar,
     width_mm, height_mm, depth_mm, qty, unit_price_jod, list_price_jod, unit_cost_jod,
     price_source, sort_order, has_countertop)                                 -- 21a
  values
    (p_quotation_id, p_product_id, p_size_id, nullif(btrim(p_section), ''), p.code,
     p.name_en, p.name_ar,
     nullif(v_w, 0), nullif(v_h, 0), nullif(v_d, 0),
     coalesce(p_qty, 1), v_list, v_list, v_cost, v_src, v_sort,
     p.takes_countertop)                                                       -- 21a
  returning * into r;
  perform set_config('alloy.quote_line_writer', 'off', true);
  return r;
end $function$;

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

  -- 20d-3-FIX: hold the header from here, so "replace" keeps the area's
  -- discount and texts (its row would otherwise be removed as empty between
  -- the delete and the first new line).
  perform set_config('alloy.quote_touch_hold', 'on', true);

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

  select coalesce(max(i.sort_order), 0) into v_sort
  from quotation_items i where i.quotation_id = p_quotation_id
    and i.price_source <> 'countertop';                                        -- 21a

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
       price_source, price_warning, sort_order, has_countertop)                -- 21a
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
       o->>'warning', v_sort,
       coalesce((select pr.takes_countertop from products pr
                 where pr.id = (o->>'product_id')::uuid), false))              -- 21a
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
-- 11. Revision: copies each area's countertop as quoted, and each line's
--     switch; countertop lines are made again, not copied. Marked 21a.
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
  c         quotation_countertops%rowtype;                                     -- 21a
  v_block   uuid;                                                              -- 21a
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
  from quotation_areas a where a.quotation_id = p_quotation_id and a.line_count > 0;   -- 20d-3-FIX
  insert into quotation_area_categories
    (quotation_id, area, category, category_ar, includes_en, includes_ar, sort_order)
  select v_new, r.area, r.category, r.category_ar, r.includes_en, r.includes_ar, r.sort_order
  from quotation_area_categories r where r.quotation_id = p_quotation_id
    and r.line_count > 0;                                                    -- 20d-3-FIX

  -- 21a: each area's countertop as quoted (material, prices, parts). Their
  -- lines are not copied: the database makes them again at the end.
  perform set_config('alloy.quote_countertop_writer', 'on', true);
  for c in select * from quotation_countertops t
           where t.quotation_id = p_quotation_id
             and exists (select 1 from quotation_areas a
                         where a.quotation_id = v_new and a.name = t.area)
  loop
    insert into quotation_countertops
      (quotation_id, area, material_id, material_name_en, material_name_ar,
       list_price_per_m_jod, price_per_m_jod, cost_per_m_jod,
       list_cutout_price_jod, cutout_price_jod, cutout_cost_jod, overhang_mm, depth_mm)
    values
      (v_new, c.area, c.material_id, c.material_name_en, c.material_name_ar,
       c.list_price_per_m_jod, c.price_per_m_jod, c.cost_per_m_jod,
       c.list_cutout_price_jod, c.cutout_price_jod, c.cutout_cost_jod, c.overhang_mm, c.depth_mm)
    returning id into v_block;
    insert into quotation_countertop_parts
      (countertop_id, kind, label_en, label_ar, length_mm, width_mm, qty, sort_order)
    select v_block, t.kind, t.label_en, t.label_ar, t.length_mm, t.width_mm, t.qty, t.sort_order
    from quotation_countertop_parts t where t.countertop_id = c.id
    order by t.sort_order, t.id;
  end loop;
  perform set_config('alloy.quote_countertop_writer', 'off', true);

  perform set_config('alloy.quote_line_writer', 'on', true);
  for i in select * from quotation_items q
           where q.quotation_id = p_quotation_id
             and q.price_source <> 'countertop'                                -- 21a
           order by q.sort_order, q.id
  loop
    insert into quotation_items
      (quotation_id, product_id, size_id, section, item_no, code, description, description_ar,
       width_mm, height_mm, depth_mm, qty, unit_price_jod, list_price_jod, unit_cost_jod,
       price_source, price_warning, notes, sort_order, category,               -- 20d
       has_countertop)                                                         -- 21a
    values
      (v_new, i.product_id, i.size_id, i.section, i.item_no, i.code, i.description,
       i.description_ar, i.width_mm, i.height_mm, i.depth_mm, i.qty, i.unit_price_jod,
       i.list_price_jod, i.unit_cost_jod, i.price_source, i.price_warning, i.notes, i.sort_order,
       i.category,                                                             -- 20d
       i.has_countertop)                                                       -- 21a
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
-- 12. Rename an area: its countertop lines follow. Marked 21a.
-- ---------------------------------------------------------------------------
create or replace function public.quotation_rename_area(p_quotation_id uuid, p_old text, p_new text)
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

  -- 21a: with the line writer on, so the area's countertop lines follow too
  -- (only the section changes; the countertop itself follows the area row
  -- through its foreign key).
  perform set_config('alloy.quote_line_writer', 'on', true);
  update quotation_items set section = nullif(v_new, '')
  where quotation_id = p_quotation_id and btrim(coalesce(section, '')) = v_old;
  perform set_config('alloy.quote_line_writer', 'off', true);
end $function$;

-- ---------------------------------------------------------------------------
-- 13. Rights (everything runs with the caller's rights: the office-only row
--     policies apply inside the functions too)
-- ---------------------------------------------------------------------------
revoke all on function public.quotation_countertops_guard()            from public, anon, authenticated;
revoke all on function public.quotation_countertop_part_labels()       from public, anon, authenticated;
revoke all on function public.quotation_countertops_touch()            from public, anon, authenticated;
revoke all on function public.countertop_per_metre(numeric, text, numeric, numeric, numeric) from public, anon;
revoke all on function public.quotation_refresh_countertops(uuid)      from public, anon;
revoke all on function public.quotation_set_countertop(uuid, text, uuid) from public, anon;
grant execute on function public.countertop_per_metre(numeric, text, numeric, numeric, numeric) to authenticated;
grant execute on function public.quotation_refresh_countertops(uuid)   to authenticated;
grant execute on function public.quotation_set_countertop(uuid, text, uuid) to authenticated;
