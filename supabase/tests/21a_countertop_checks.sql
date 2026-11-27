-- Stage 21a countertop checks.
-- Paste ONE block at a time into the Supabase SQL editor and run it.
-- Every block ends by raising "RESULT ..." on purpose: the editor shows it as
-- a red message, and that also undoes everything the block did.
-- Nothing in this file leaves any change in the database (not even a used
-- quotation number).
--
-- C0 runs BEFORE the migration; the same block again right after it is C1.
-- C2-C9 need the migration.
-- C7 and C9 use the 17d test user  factory.test@alloy.test  (may stay deactivated).
--
-- The worked example (C3-C6). Material "TEST quartz": 120.000 per linear metre
-- retail, 70.000 cost, cut-out 15.000 (cost 8.000). Settings as shipped:
-- overhang 20 mm, depth 600 mm. Area Kitchen:
--   four base cabinets 580 deep that take a top: 900 + 600 + 800 + 450 = 2750 mm
--   one wall cabinet that does not
--   work surface   2750 x (580 + 20) / 600          = 2.75 m  x 120 = 330.000
--   wall cladding  2750 x 570 / 600 = 2.6125 -> 2.62 m        x 120 = 314.400
--   waterfall side  880 x 600 / 600                 = 0.88 m  x 120 = 105.600
--   cut-outs       2 x 15.000                                       =  30.000
--   countertop 780.000 | cabinets 450.000 | subtotal 1230.000 | tax 16 % 196.800 | total 1426.800

-- ===== C0 (BEFORE the migration) and C1 (AFTER): no quotation total moved ====
-- Run C0 before applying, keep the line it prints. Run the SAME block again
-- after applying: the two lines must be identical, letter for letter.
do $$
declare n int; t numeric; h text;
begin
  select count(*), coalesce(sum(q.total_jod), 0),
         md5(coalesce(string_agg(concat_ws('|', q.code, q.status, q.subtotal_jod, q.discount_jod, q.tax_jod, q.total_jod), ';'
             order by q.code), ''))
    into n, t, h
  from quotations q;
  raise exception 'RESULT C0/C1 -> quotations % | sum of totals % | fingerprint %', n, t, h;
end $$;

-- ===== C2: a price per metre from a price per metre, per m2 or per sheet =====
-- Wanted: per metre 120.000 | per m2 200 gives 120.000 | per sheet 768 gives 90.000 | per sheet 400 gives 46.875
--         | per m2 200 at depth 650 gives 130.000 | models that take a top 0
--         | lines that take a top or are countertop lines 0
do $$
declare a numeric; b numeric; c numeric; d numeric; e numeric; n1 int; n2 int;
begin
  a := countertop_per_metre(120, 'lm', null, null, 600);
  b := countertop_per_metre(200, 'm2', 3200, 1600, 600);          -- 200 x 0.6
  c := countertop_per_metre(768, 'sheet', 3200, 1600, 600);       -- a 5.12 m2 sheet gives 8.5333 m
  d := countertop_per_metre(400, 'sheet', 3200, 1600, 600);
  e := countertop_per_metre(200, 'm2', null, null, 650);
  select count(*) into n1 from products where takes_countertop;
  select count(*) into n2 from quotation_items where has_countertop or price_source = 'countertop';
  raise exception 'RESULT C2 -> per metre % | per m2 200 gives % | per sheet 768 gives % | per sheet 400 gives % | per m2 200 at depth 650 gives % | models that take a top % | lines that take a top or are countertop lines %',
    a, b, c, d, e, n1, n2;
end $$;

-- ===== C3: the worked example ================================================
-- Wanted: TEST quartz at 120.000 per metre (cost 70.000), overhang 20.0, depth 600.0, run 2750.0
--         | parts [Work surface 2.75 m 330.000] [Wall cladding 2.62 m 314.400] [Waterfall side 0.88 m 105.600] [Cut-outs - m 30.000] [Plinth 0.00 m 0.000 no line]
--         | lines [Work surface 2.75 x 120.000 = 330.000 cost 70.000] [Wall cladding 2.62 x 120.000 = 314.400 cost 70.000] [Waterfall side 0.88 x 120.000 = 105.600 cost 70.000] [Cut-outs 2.00 x 15.000 = 30.000 cost 8.000]
--         | category Countertop 780.000 in area [Kitchen] | subtotal 1230.000 | tax 196.800 | total 1426.800
do $$
declare v_client uuid; v_q uuid; v_m uuid; v_b uuid; r record; x record; parts text := ''; lines text := ''; cat record; blk record;
begin
  insert into clients (full_name, phone) values ('TEST client 21a', '0790000000') returning id into v_client;
  insert into countertop_materials (name_en, name_ar, price_unit, cost_jod, price_jod, cutout_price_jod, cutout_cost_jod)
    values ('TEST quartz', 'كوارتز', 'lm', 70, 120, 15, 8) returning id into v_m;
  insert into quotations (client_id, tax_pct) values (v_client, 16) returning id into v_q;
  insert into quotation_items (quotation_id, description, qty, unit_price_jod, section, width_mm, height_mm, depth_mm, has_countertop, sort_order) values
    (v_q, 'TEST B900', 1, 100, 'Kitchen', 900, 880, 580, true, 1), (v_q, 'TEST B600', 1, 100, 'Kitchen', 600, 880, 580, true, 2),
    (v_q, 'TEST B800', 1, 100, 'Kitchen', 800, 880, 580, true, 3), (v_q, 'TEST B450', 1, 100, 'Kitchen', 450, 880, 580, true, 4),
    (v_q, 'TEST wall', 1, 50, 'Kitchen', 900, 720, 350, false, 5);
  v_b := quotation_set_countertop(v_q, ' Kitchen ', v_m);
  insert into quotation_countertop_parts (countertop_id, kind, length_mm, width_mm, qty, sort_order) values
    (v_b, 'cladding', 2750, 570, 1, 1), (v_b, 'waterfall', 880, 600, 1, 2), (v_b, 'cutout', null, null, 2, 3),
    (v_b, 'plinth', 0, 100, 1, 4);
  select * into blk from quotation_countertops where id = v_b;
  for x in select * from quotation_countertop_parts where countertop_id = v_b order by sort_order loop
    parts := parts || ' [' || x.label_en || ' ' || coalesce(x.metres::text, '-') || ' m ' || x.amount_jod
                   || case when x.item_id is null then ' no line' else '' end || ']';
  end loop;
  for x in select * from quotation_items where quotation_id = v_q and price_source = 'countertop' order by sort_order loop
    lines := lines || ' [' || x.description || ' ' || x.qty || ' x ' || x.unit_price_jod || ' = ' || x.line_total_jod
                   || ' cost ' || x.unit_cost_jod || ']';
  end loop;
  select * into cat from quotation_area_categories where quotation_id = v_q and category = 'Countertop';
  select * into r from quotations where id = v_q;
  raise exception 'RESULT C3 -> % at % per metre (cost %), overhang %, depth %, run % | parts% | lines% | category Countertop % in area [%] | subtotal % | tax % | total %',
    blk.material_name_en, blk.price_per_m_jod, blk.cost_per_m_jod, blk.overhang_mm, blk.depth_mm, blk.run_mm,
    parts, lines, cat.amount_jod, cat.area, r.subtotal_jod, r.tax_jod, r.total_jod;
end $$;

-- ===== C4: switches and prices; what the app cannot change ====================
-- One cabinet stops taking a top (450), overhang 40 mm, price charged 110.
--   work surface 2300 x 620 / 600 = 2.3767 -> 2.38 m x 110 = 261.800
-- Wanted: TEST quartz price 110.000 list 120.000 cost 70.000 overhang 40.0 depth 600.0 run 2300.0
--         | parts [top 2.38 m 261.800] [cladding 2.62 m 288.200] | subtotal 950.000 total 1102.000
--         | edit a countertop line REFUSED | countertop typed in by hand REFUSED | second work surface REFUSED
--         | remove the work surface REFUSED | forged countertop lines kept 0
--         | after deleting the countertop lines they are back: 2
do $$
declare v_client uuid; v_q uuid; v_m uuid; v_b uuid; r record; x record; blk record; parts text := ''; res text := ''; n int;
begin
  insert into clients (full_name, phone) values ('TEST client 21a', '0790000000') returning id into v_client;
  insert into countertop_materials (name_en, price_unit, cost_jod, price_jod, cutout_price_jod, cutout_cost_jod)
    values ('TEST quartz', 'lm', 70, 120, 15, 8) returning id into v_m;
  insert into quotations (client_id, tax_pct) values (v_client, 16) returning id into v_q;
  insert into quotation_items (quotation_id, description, qty, unit_price_jod, section, width_mm, height_mm, depth_mm, has_countertop, sort_order) values
    (v_q, 'TEST B900', 1, 100, 'Kitchen', 900, 880, 580, true, 1), (v_q, 'TEST B600', 1, 100, 'Kitchen', 600, 880, 580, true, 2),
    (v_q, 'TEST B800', 1, 100, 'Kitchen', 800, 880, 580, true, 3), (v_q, 'TEST B450', 1, 100, 'Kitchen', 450, 880, 580, true, 4);
  v_b := quotation_set_countertop(v_q, 'Kitchen', v_m);
  insert into quotation_countertop_parts (countertop_id, kind, length_mm, width_mm, sort_order)
    values (v_b, 'cladding', 2750, 570, 1);

  update quotation_items set has_countertop = false where quotation_id = v_q and description = 'TEST B450';
  -- the app sends everything; only the overhang and the price charged may stick
  update quotation_countertops set overhang_mm = 40, price_per_m_jod = 110,
         list_price_per_m_jod = 1, cost_per_m_jod = 1, depth_mm = 100, run_mm = 5, material_name_en = 'X'
   where id = v_b;
  update quotation_countertop_parts set metres = 99, amount_jod = 1, kind = 'other' where countertop_id = v_b;
  select * into blk from quotation_countertops where id = v_b;
  for x in select * from quotation_countertop_parts where countertop_id = v_b order by sort_order loop
    parts := parts || ' [' || x.kind || ' ' || x.metres || ' m ' || x.amount_jod || ']';
  end loop;
  select * into r from quotations where id = v_q;

  begin update quotation_items set unit_price_jod = 1 where quotation_id = v_q and price_source = 'countertop';
        res := 'edit a countertop line ALLOWED (HOLE)';
  exception when others then res := 'edit a countertop line REFUSED'; end;
  begin insert into quotation_countertops (quotation_id, area, material_id, material_name_en, list_price_per_m_jod, price_per_m_jod, cost_per_m_jod, overhang_mm, depth_mm)
          values (v_q, '', v_m, 'x', 1, 1, 1, 20, 600);
        res := res || ' | countertop typed in by hand ALLOWED (HOLE)';
  exception when others then res := res || ' | countertop typed in by hand REFUSED'; end;
  begin insert into quotation_countertop_parts (countertop_id, kind) values (v_b, 'top');
        res := res || ' | second work surface ALLOWED (HOLE)';
  exception when others then res := res || ' | second work surface REFUSED'; end;
  begin delete from quotation_countertop_parts where countertop_id = v_b and kind = 'top';
        res := res || ' | remove the work surface ALLOWED (HOLE)';
  exception when others then res := res || ' | remove the work surface REFUSED'; end;
  insert into quotation_items (quotation_id, description, unit_price_jod, section, price_source, has_countertop)
    values (v_q, 'TEST forged', 5, 'Kitchen', 'countertop', true);
  select count(*) into n from quotation_items where quotation_id = v_q and description = 'TEST forged' and price_source = 'countertop';
  res := res || ' | forged countertop lines kept ' || n;
  delete from quotation_items where quotation_id = v_q and price_source = 'countertop';
  select count(*) into n from quotation_items where quotation_id = v_q and price_source = 'countertop';
  res := res || ' | after deleting the countertop lines they are back: ' || n;
  raise exception 'RESULT C4 -> % price % list % cost % overhang % depth % run % | parts% | subtotal % total % | %',
    blk.material_name_en, blk.price_per_m_jod, blk.list_price_per_m_jod, blk.cost_per_m_jod, blk.overhang_mm,
    blk.depth_mm, blk.run_mm, parts, r.subtotal_jod, r.total_jod, res;
end $$;

-- ===== C5: the switch is copied from the model; rename and revision ==========
-- Wanted: from the catalogue: base takes a top t, wall f, unknown imported item f | total 774.880
--         | after rename: countertop in [Main kitchen], its lines in [Main kitchen], total 774.880
--         | revision: parts 2, countertop lines 2, total 774.880, a part reads "Work surface 1.80 / My table 1.60"
do $$
declare v_client uuid; v_q uuid; v_r uuid; v_m uuid; v_b uuid; v_p1 uuid; v_p2 uuid; l1 record; l2 record; n int; t1 numeric; t2 numeric;
        a text; s text; rp int; rl int; imp boolean;
begin
  insert into clients (full_name, phone) values ('TEST client 21a', '0790000000') returning id into v_client;
  insert into countertop_materials (name_en, price_unit, cost_jod, price_jod) values ('TEST quartz', 'lm', 70, 120) returning id into v_m;
  insert into products (name_en, code, item_kind, unit_price_jod, width_mm, height_mm, depth_mm, takes_countertop)
    values ('TEST base 21a', 'T21A-BASE', 'component', 100, 900, 880, 580, true) returning id into v_p1;
  insert into products (name_en, code, item_kind, unit_price_jod, width_mm, height_mm, depth_mm)
    values ('TEST wall 21a', 'T21A-WALL', 'component', 60, 900, 720, 350) returning id into v_p2;
  insert into quotations (client_id, tax_pct) values (v_client, 16) returning id into v_q;
  select * into l1 from quotation_add_product(v_q, v_p1, null, 2, 'Kitchen');
  select * into l2 from quotation_add_product(v_q, v_p2, null, 1, 'Kitchen');
  perform quotation_import_items(v_q,
    '[{"item_no":"1","code":"T21A-NOPE","description":"d","width_mm":600,"height_mm":720,"depth_mm":560,"lines":[]}]'::jsonb,
    'Kitchen', false);
  select has_countertop into imp from quotation_items where quotation_id = v_q and code = 'T21A-NOPE';
  v_b := quotation_set_countertop(v_q, 'Kitchen', v_m);
  insert into quotation_countertop_parts (countertop_id, kind, label_en, length_mm, width_mm, sort_order)
    values (v_b, 'table', 'My table', 1200, 800, 1);
  select total_jod into t1 from quotations where id = v_q;

  perform quotation_rename_area(v_q, 'Kitchen', 'Main kitchen');
  select c.area into a from quotation_countertops c where c.id = v_b;
  select string_agg(distinct coalesce(i.section, '-'), ',') into s from quotation_items i
   where i.quotation_id = v_q and i.price_source = 'countertop';
  select total_jod into t2 from quotations where id = v_q;

  v_r := revise_quotation(v_q);
  select count(*) into rp from quotation_countertop_parts p join quotation_countertops c on c.id = p.countertop_id
   where c.quotation_id = v_r;
  select count(*) into rl from quotation_items where quotation_id = v_r and price_source = 'countertop';
  raise exception 'RESULT C5 -> from the catalogue: base takes a top %, wall %, unknown imported item % | total % | after rename: countertop in [%], its lines in [%], total % | revision: parts %, countertop lines %, total %, a part reads "%"',
    l1.has_countertop, l2.has_countertop, imp, t1, a, s, t2, rp, rl,
    (select total_jod from quotations where id = v_r),
    (select string_agg(p.label_en || ' ' || p.metres, ' / ' order by p.sort_order) from quotation_countertop_parts p
       join quotation_countertops c on c.id = p.countertop_id where c.quotation_id = v_r);
end $$;

-- ===== C6: frozen once sent; removing the countertop =========================
-- Wanted: sent at 241.280 | overhang REFUSED | new part REFUSED | change material REFUSED
--         | remove countertop REFUSED | switch on a line REFUSED | refresh keeps 241.280
--         | back to draft, countertop removed: countertop lines 0, total 116.000
do $$
declare v_client uuid; v_q uuid; v_m uuid; v_b uuid; res text := ''; t0 numeric; t1 numeric; n int; t2 numeric;
begin
  insert into clients (full_name, phone) values ('TEST client 21a', '0790000000') returning id into v_client;
  insert into countertop_materials (name_en, price_unit, cost_jod, price_jod) values ('TEST quartz', 'lm', 70, 120) returning id into v_m;
  insert into quotations (client_id, tax_pct) values (v_client, 16) returning id into v_q;
  insert into quotation_items (quotation_id, description, qty, unit_price_jod, section, width_mm, height_mm, depth_mm, has_countertop)
    values (v_q, 'TEST B900', 1, 100, 'Kitchen', 900, 880, 580, true);
  v_b := quotation_set_countertop(v_q, 'Kitchen', v_m);
  update quotations set status = 'sent' where id = v_q;
  select total_jod into t0 from quotations where id = v_q;

  begin update quotation_countertops set overhang_mm = 100 where id = v_b;
        res := 'overhang ALLOWED (HOLE)';
  exception when others then res := 'overhang REFUSED'; end;
  begin insert into quotation_countertop_parts (countertop_id, kind, length_mm, width_mm) values (v_b, 'table', 1000, 600);
        res := res || ' | new part ALLOWED (HOLE)';
  exception when others then res := res || ' | new part REFUSED'; end;
  begin perform quotation_set_countertop(v_q, 'Kitchen', v_m);
        res := res || ' | change material ALLOWED (HOLE)';
  exception when others then res := res || ' | change material REFUSED'; end;
  begin delete from quotation_countertops where id = v_b;
        res := res || ' | remove countertop ALLOWED (HOLE)';
  exception when others then res := res || ' | remove countertop REFUSED'; end;
  begin update quotation_items set has_countertop = false where quotation_id = v_q;
        res := res || ' | switch on a line ALLOWED (HOLE)';
  exception when others then res := res || ' | switch on a line REFUSED'; end;
  perform quotation_refresh_countertops(v_q);
  select total_jod into t1 from quotations where id = v_q;

  update quotations set status = 'draft' where id = v_q;
  delete from quotation_countertops where id = v_b;
  select count(*) into n from quotation_items where quotation_id = v_q and price_source = 'countertop';
  select total_jod into t2 from quotations where id = v_q;
  raise exception 'RESULT C6 -> sent at % | % | refresh keeps % | back to draft, countertop removed: countertop lines %, total %',
    t0, res, t1, n, t2;
end $$;

-- ===== C7: a factory worker sees and does nothing here ========================
-- Wanted: factory worker reads materials 0 of 1, countertops 0 of 1, parts 0 of 1 | material change 0 rows
--         | new material REFUSED | set countertop REFUSED | new part REFUSED
do $$
declare uid uuid; v_client uuid; v_q uuid; v_m uuid; v_b uuid; a int; b int; c int; n int; res text := '';
begin
  select id into uid from auth.users where email = 'factory.test@alloy.test';
  if uid is null then raise exception 'SETUP: test user not found'; end if;
  update public.profiles set role = 'factory_worker', is_active = true where id = uid;
  insert into clients (full_name, phone) values ('TEST client 21a', '0790000000') returning id into v_client;
  insert into countertop_materials (name_en, price_unit, cost_jod, price_jod) values ('TEST quartz', 'lm', 70, 120) returning id into v_m;
  insert into quotations (client_id) values (v_client) returning id into v_q;
  insert into quotation_items (quotation_id, description, unit_price_jod, section, width_mm, depth_mm, has_countertop)
    values (v_q, 'TEST B900', 50, 'Kitchen', 900, 580, true);
  v_b := quotation_set_countertop(v_q, 'Kitchen', v_m);

  perform set_config('request.jwt.claims',
    json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into a from public.countertop_materials where id = v_m;
  select count(*) into b from public.quotation_countertops where id = v_b;
  select count(*) into c from public.quotation_countertop_parts where countertop_id = v_b;
  update public.countertop_materials set price_jod = 1 where id = v_m;
  get diagnostics n = row_count;
  res := 'material change ' || n || ' rows';
  begin insert into public.countertop_materials (name_en) values ('x');
        res := res || ' | new material ALLOWED (HOLE)';
  exception when others then res := res || ' | new material REFUSED'; end;
  begin perform public.quotation_set_countertop(v_q, 'Kitchen', v_m);
        res := res || ' | set countertop ALLOWED (HOLE)';
  exception when others then res := res || ' | set countertop REFUSED'; end;
  begin insert into public.quotation_countertop_parts (countertop_id, kind, length_mm, width_mm) values (v_b, 'table', 1000, 600);
        res := res || ' | new part ALLOWED (HOLE)';
  exception when others then res := res || ' | new part REFUSED'; end;
  raise exception 'RESULT C7 -> factory worker reads materials % of 1, countertops % of 1, parts % of 1 | %', a, b, c, res;
end $$;

-- ===== C8: an emptied area takes its countertop with it; the library ==========
-- Wanted: countertop for an area with no lines REFUSED | deactivated material REFUSED
--         | delete a quoted material REFUSED | library price now 999, quotation still charges 120.000
--         | kitchen emptied: countertops 0, countertop lines 0, areas 1, total 696.000
do $$
declare v_client uuid; v_q uuid; v_m uuid; v_m2 uuid; v_b uuid; n1 int; n2 int; n3 int; res text := ''; t numeric; p numeric;
begin
  insert into clients (full_name, phone) values ('TEST client 21a', '0790000000') returning id into v_client;
  insert into countertop_materials (name_en, price_unit, cost_jod, price_jod) values ('TEST quartz', 'lm', 70, 120) returning id into v_m;
  insert into countertop_materials (name_en, price_unit, cost_jod, price_jod, is_active) values ('TEST old stone', 'lm', 70, 120, false) returning id into v_m2;
  insert into quotations (client_id, tax_pct) values (v_client, 16) returning id into v_q;
  insert into quotation_items (quotation_id, description, qty, unit_price_jod, section, width_mm, height_mm, depth_mm, has_countertop) values
    (v_q, 'TEST B900', 1, 100, 'Kitchen', 900, 880, 580, true), (v_q, 'TEST robe', 1, 500, 'Bedroom', 1800, 2400, 600, false);
  v_b := quotation_set_countertop(v_q, 'Kitchen', v_m);

  begin perform quotation_set_countertop(v_q, 'Hall', v_m);
        res := 'countertop for an area with no lines ALLOWED (HOLE)';
  exception when others then res := 'countertop for an area with no lines REFUSED'; end;
  begin perform quotation_set_countertop(v_q, 'Bedroom', v_m2);
        res := res || ' | deactivated material ALLOWED (HOLE)';
  exception when others then res := res || ' | deactivated material REFUSED'; end;
  begin delete from countertop_materials where id = v_m;
        res := res || ' | delete a quoted material ALLOWED (HOLE)';
  exception when others then res := res || ' | delete a quoted material REFUSED'; end;
  -- a later price change in the library does not reach the quotation
  update countertop_materials set price_jod = 999 where id = v_m;
  update quotation_items set qty = 1 where quotation_id = v_q and description = 'TEST B900';
  select price_per_m_jod into p from quotation_countertops where id = v_b;

  -- the cabinet moves to the bedroom: the kitchen is empty, its countertop goes
  update quotation_items set section = 'Bedroom' where quotation_id = v_q and description = 'TEST B900';
  select count(*) into n1 from quotation_countertops where quotation_id = v_q;
  select count(*) into n2 from quotation_items where quotation_id = v_q and price_source = 'countertop';
  select count(*) into n3 from quotation_areas where quotation_id = v_q;
  select total_jod into t from quotations where id = v_q;
  raise exception 'RESULT C8 -> % | library price now 999, quotation still charges % | kitchen emptied: countertops %, countertop lines %, areas %, total %',
    res, p, n1, n2, n3, t;
end $$;

-- ===== C9: an office user does the whole job through the app's rights ========
-- (the other blocks run with the SQL editor's rights; this one acts as an
-- office user: the test user is made a sales manager for the block only)
-- A cabinet 900 x 580 at 100.000, quartz at 120.000 per metre, two cut-outs
-- at 15.000, cladding 900 x 570 -> 0.86 m:  100 + 108 + 30 + 103.200 = 341.200
-- Wanted: office user: subtotal 341.200 | revision subtotal 341.200
--         | cabinet removed: countertops 0, lines 0, areas 0 | sending the emptied quotation REFUSED
--         | revision deleted, its countertops left 0
do $$
declare uid uuid; v_client uuid; v_q uuid; v_r uuid; v_m uuid; v_b uuid; t1 numeric; t2 numeric; n1 int; n2 int; n3 int; n4 int; res text;
begin
  select id into uid from auth.users where email = 'factory.test@alloy.test';
  if uid is null then raise exception 'SETUP: test user not found'; end if;
  update public.profiles set role = 'sales_manager', is_active = true where id = uid;
  insert into clients (full_name, phone) values ('TEST client 21a', '0790000000') returning id into v_client;
  insert into countertop_materials (name_en, price_unit, cost_jod, price_jod, cutout_price_jod)
    values ('TEST quartz', 'lm', 70, 120, 15) returning id into v_m;

  perform set_config('request.jwt.claims',
    json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  set local role authenticated;
  insert into public.quotations (client_id, tax_pct) values (v_client, 16) returning id into v_q;
  insert into public.quotation_items (quotation_id, description, qty, unit_price_jod, section, width_mm, height_mm, depth_mm, has_countertop)
    values (v_q, 'TEST B900', 1, 100, 'Kitchen', 900, 880, 580, true);
  v_b := public.quotation_set_countertop(v_q, 'Kitchen', v_m);
  insert into public.quotation_countertop_parts (countertop_id, kind, length_mm, width_mm, qty, sort_order) values
    (v_b, 'cutout', null, null, 2, 1), (v_b, 'cladding', 900, 570, 1, 2);
  select subtotal_jod into t1 from public.quotations where id = v_q;
  v_r := public.revise_quotation(v_q);
  select subtotal_jod into t2 from public.quotations where id = v_r;

  -- the cabinet goes: the countertop, its cut-outs and cladding, and the area go too
  delete from public.quotation_items where quotation_id = v_q and description = 'TEST B900';
  select count(*) into n1 from public.quotation_countertops where quotation_id = v_q;
  select count(*) into n2 from public.quotation_items where quotation_id = v_q;
  select count(*) into n3 from public.quotation_areas where quotation_id = v_q;
  begin update public.quotations set status = 'sent' where id = v_q;
        res := 'sending the emptied quotation ALLOWED (HOLE)';
  exception when others then res := 'sending the emptied quotation REFUSED'; end;
  -- a draft with a countertop written in this same transaction can be deleted
  delete from public.quotations where id = v_r;
  select count(*) into n4 from public.quotation_countertops where quotation_id = v_r;
  raise exception 'RESULT C9 -> office user: subtotal % | revision subtotal % | cabinet removed: countertops %, lines %, areas % | % | revision deleted, its countertops left %',
    t1, t2, n1, n2, n3, res, n4;
end $$;
