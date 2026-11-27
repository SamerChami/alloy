-- Stage 20d-3-FIX — areas and category rows live only while they have lines
--
-- Found by the tester (27 Nov 2026): an area whose lines were all removed kept
-- its row, with its discount, Arabic name and place in the order. Using the
-- same name again later silently brought the old discount back, and put the
-- area in its old place on the paper.
--
-- Now: when the last line leaves an area (or a category of an area), its row
-- is removed. A new area always starts with no discount and goes last.
-- Kept on purpose: "replace this area's lines" in the SketchUp import and a
-- revision keep the area's discount and texts.
-- No total changes: a row with no lines never counted.

-- ---------------------------------------------------------------------------
-- 1. Refresh: same as Stage 20d-1, plus the two deletes at the end.
-- ---------------------------------------------------------------------------
create or replace function public.quotation_refresh_areas(p_quotation_id uuid)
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

  -- 20d-3-FIX: an area or a category with no lines left is removed, so a
  -- forgotten discount or text cannot come back when the name is used again.
  -- (Category rows of a removed area go with it through the foreign key.)
  delete from quotation_area_categories r
  where r.quotation_id = p_quotation_id and r.line_count = 0;
  delete from quotation_areas a
  where a.quotation_id = p_quotation_id and a.line_count = 0;

  perform set_config('alloy.quote_area_writer', 'off', true);
end $function$;

-- ---------------------------------------------------------------------------
-- 2. Import: the hold starts before the "replace" delete (was: after it).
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
-- 3. A revision copies only the areas and category rows that have lines
--    (the source may be an older quotation that still has empty ones).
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
  from quotation_areas a where a.quotation_id = p_quotation_id and a.line_count > 0;   -- 20d-3-FIX
  insert into quotation_area_categories
    (quotation_id, area, category, category_ar, includes_en, includes_ar, sort_order)
  select v_new, r.area, r.category, r.category_ar, r.includes_en, r.includes_ar, r.sort_order
  from quotation_area_categories r where r.quotation_id = p_quotation_id
    and r.line_count > 0;                                                    -- 20d-3-FIX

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
-- 4. Existing quotations: remove the empty rows that are already there.
-- ---------------------------------------------------------------------------
select public.quotation_refresh_areas(q.id) from public.quotations q;
