-- Stage 21e — The wall behind each cabinet: upstand or full cladding, per cabinet
--
-- Samer's rule (27 Nov 2026): cladding is decided cabinet by cabinet, by the
-- wall behind it. The same base model can stand under full cladding next to
-- the hob and under a 6 cm upstand next to the sink. By default a cabinet has
-- neither; it is always one or the other, never both.
--
--   * every quoted line gets wall_finish: none | upstand | cladding
--     (on the line, not on the model: the same model is used both ways)
--   * an area's countertop gets two heights of its own (from the settings:
--     upstand 60 mm, cladding 570 mm), which can be changed per area
--   * the database keeps one worked-out part per finish in use:
--       length = total width of the area's cabinets marked with that finish
--       height = the countertop's height for it
--     priced like every other part (area / depth, up to 0.01 m, x price per
--     metre). It appears with the first marked cabinet and goes with the last.
--   * worked-out parts (the work surface and these two) are flagged auto: the
--     app can rename them, not resize or remove them
--   * a part typed by hand (also an upstand or cladding one, for a stretch of
--     wall with no cabinet under it) stays possible, as before
-- No existing total changes: every existing line starts at "none".

-- ---------------------------------------------------------------------------
-- 1. New columns
-- ---------------------------------------------------------------------------
alter table public.quotation_items
  add column wall_finish text not null default 'none'
    check (wall_finish in ('none', 'upstand', 'cladding'));

alter table public.quotation_countertops
  add column upstand_height_mm  numeric(6,1) not null default 60
    check (upstand_height_mm > 0 and upstand_height_mm <= 3000),
  add column cladding_height_mm numeric(6,1) not null default 570
    check (cladding_height_mm > 0 and cladding_height_mm <= 3000);
-- (new countertops take the two heights from pricing_settings; the defaults
--  above only fill the countertops that exist already)

-- the settings may not hold a height a countertop would refuse (21e review)
alter table public.pricing_settings
  add constraint pricing_settings_countertop_heights_max
    check (countertop_upstand_height_mm <= 3000 and countertop_cladding_height_mm <= 3000);

alter table public.quotation_countertop_parts
  add column auto boolean not null default false;
-- the work surfaces that exist already are worked-out parts
alter table public.quotation_countertop_parts disable trigger user;
update public.quotation_countertop_parts set auto = true where kind = 'top';
alter table public.quotation_countertop_parts enable trigger user;

alter table public.quotation_countertop_parts
  add constraint quotation_countertop_parts_auto_kinds
    check (not auto or kind in ('top', 'upstand', 'cladding')),
  add constraint quotation_countertop_parts_top_is_auto
    check (kind <> 'top' or auto);
create unique index quotation_countertop_parts_one_auto
  on public.quotation_countertop_parts (countertop_id, kind) where auto;

-- ---------------------------------------------------------------------------
-- 2. Line guard (20a + 20c + 20d + 21a): a countertop line has no wall
--    finish. One added line, marked 21e.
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
    new.wall_finish    := 'none';        -- 21e
  end if;
  return new;
end $function$;

-- ---------------------------------------------------------------------------
-- 3. Countertop guard (21a): worked-out parts cannot be resized or removed by
--    the app, and the app cannot make one. The two heights on a countertop
--    may be changed by the app (nothing to add for that). Marked 21e.
-- ---------------------------------------------------------------------------
create or replace function public.quotation_countertops_guard()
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
    if v_block and old.auto then                                       -- 21e: was kind = 'top'
      raise exception '% is worked out from the cabinets and cannot be removed. Change the cabinets, or remove the countertop.',
        coalesce(old.label_en, 'This part');
    end if;
    return old;
  end if;
  if tg_op = 'INSERT' then
    if new.kind = 'top' then
      raise exception 'The work surface is added with the countertop itself.';
    end if;
    new.metres := null;  new.amount_jod := 0;  new.item_id := null;
    new.auto := false;                                                 -- 21e: typed parts only
  else
    new.id := old.id;  new.countertop_id := old.countertop_id;  new.kind := old.kind;
    new.auto := old.auto;                                              -- 21e
    if old.auto then                     -- 21e: its sizes come from the cabinets
      new.length_mm := old.length_mm;  new.width_mm := old.width_mm;  new.qty := old.qty;
    end if;
    new.metres := old.metres;  new.amount_jod := old.amount_jod;
    if new.item_id is not null then
      new.item_id := old.item_id;        -- may only be cleared (its line was deleted)
    end if;
  end if;
  return new;
end $function$;

-- ---------------------------------------------------------------------------
-- 4. Work out the countertops (21a) + the two wall-finish parts. Marked 21e.
-- ---------------------------------------------------------------------------
create or replace function public.quotation_refresh_countertops(p_quotation_id uuid)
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
  v_up     numeric;                                                    -- 21e
  v_clad   numeric;                                                    -- 21e
  k        record;                                                     -- 21e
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

    -- 21e: the wall behind each cabinet. Total width of the area's cabinets
    -- marked "upstand" and of those marked "cladding"; each total is one
    -- worked-out part (length = that width, height = the countertop's own
    -- setting), made when the first cabinet is marked and removed with the last.
    -- (rounded to the 0.1 mm the part's length is stored at: 21e review)
    select round(coalesce(sum(i.qty * i.width_mm) filter (where i.wall_finish = 'upstand'), 0), 1),
           round(coalesce(sum(i.qty * i.width_mm) filter (where i.wall_finish = 'cladding'), 0), 1)
      into v_up, v_clad
    from quotation_items i
    where i.quotation_id = p_quotation_id
      and btrim(coalesce(i.section, '')) = b.area
      and i.price_source <> 'countertop' and i.width_mm is not null;
    for k in select * from (values ('upstand', v_up, b.upstand_height_mm, 1),
                                   ('cladding', v_clad, b.cladding_height_mm, 2))
                           as t(kind, run, height, ord)
    loop
      if k.run > 0 then
        update quotation_countertop_parts t
        set length_mm = k.run, width_mm = k.height, qty = 1
        where t.countertop_id = b.id and t.kind = k.kind and t.auto
          and (t.length_mm, t.width_mm, t.qty) is distinct from (k.run, k.height, 1::numeric);
        if not found and not exists (select 1 from quotation_countertop_parts t
                                     where t.countertop_id = b.id and t.kind = k.kind and t.auto) then
          insert into quotation_countertop_parts (countertop_id, kind, auto, length_mm, width_mm, qty, sort_order)
          values (b.id, k.kind, true, k.run, k.height, 1, k.ord);
        end if;
      else
        delete from quotation_countertop_parts t
        where t.countertop_id = b.id and t.kind = k.kind and t.auto;
      end if;
    end loop;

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
-- 5. A new countertop takes the two heights from the settings. Marked 21e.
-- ---------------------------------------------------------------------------
create or replace function public.quotation_set_countertop(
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
  v_uph    numeric;                                                    -- 21e
  v_clh    numeric;                                                    -- 21e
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
    select s.countertop_overhang_mm, s.countertop_depth_mm,
           s.countertop_upstand_height_mm, s.countertop_cladding_height_mm     -- 21e
      into v_over, v_depth, v_uph, v_clh
    from pricing_settings s limit 1;
    v_over  := coalesce(v_over, 20);
    v_depth := coalesce(v_depth, 600);
    v_uph   := coalesce(v_uph, 60);                                            -- 21e
    v_clh   := coalesce(v_clh, 570);                                           -- 21e
  end if;
  v_price := countertop_per_metre(m.price_jod, m.price_unit, m.length_mm, m.width_mm, v_depth);
  v_cost  := countertop_per_metre(m.cost_jod,  m.price_unit, m.length_mm, m.width_mm, v_depth);

  perform set_config('alloy.quote_countertop_writer', 'on', true);
  if v_id is null then
    insert into quotation_countertops
      (quotation_id, area, material_id, material_name_en, material_name_ar,
       list_price_per_m_jod, price_per_m_jod, cost_per_m_jod,
       list_cutout_price_jod, cutout_price_jod, cutout_cost_jod, overhang_mm, depth_mm,
       upstand_height_mm, cladding_height_mm)                                  -- 21e
    values
      (p_quotation_id, v_area, m.id, m.name_en, m.name_ar,
       v_price, v_price, v_cost,
       m.cutout_price_jod, m.cutout_price_jod, m.cutout_cost_jod, v_over, v_depth,
       v_uph, v_clh)                                                           -- 21e
    returning id into v_id;
    insert into quotation_countertop_parts (countertop_id, kind, auto, sort_order)
    values (v_id, 'top', true, 0);                                             -- 21e: auto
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
-- 6. Revision copies each line's wall finish, each countertop's two heights
--    and the auto flag of its parts. Marked 21e.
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
       list_cutout_price_jod, cutout_price_jod, cutout_cost_jod, overhang_mm, depth_mm,
       upstand_height_mm, cladding_height_mm)                                  -- 21e
    values
      (v_new, c.area, c.material_id, c.material_name_en, c.material_name_ar,
       c.list_price_per_m_jod, c.price_per_m_jod, c.cost_per_m_jod,
       c.list_cutout_price_jod, c.cutout_price_jod, c.cutout_cost_jod, c.overhang_mm, c.depth_mm,
       c.upstand_height_mm, c.cladding_height_mm)                              -- 21e
    returning id into v_block;
    insert into quotation_countertop_parts
      (countertop_id, kind, auto, label_en, label_ar, length_mm, width_mm, qty, sort_order)   -- 21e: auto
    select v_block, t.kind, t.auto, t.label_en, t.label_ar, t.length_mm, t.width_mm, t.qty, t.sort_order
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
       has_countertop, wall_finish)                                            -- 21a, 21e
    values
      (v_new, i.product_id, i.size_id, i.section, i.item_no, i.code, i.description,
       i.description_ar, i.width_mm, i.height_mm, i.depth_mm, i.qty, i.unit_price_jod,
       i.list_price_jod, i.unit_cost_jod, i.price_source, i.price_warning, i.notes, i.sort_order,
       i.category,                                                             -- 20d
       i.has_countertop, i.wall_finish)                                        -- 21a, 21e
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
