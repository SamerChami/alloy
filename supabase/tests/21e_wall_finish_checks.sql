-- Stage 21e wall-finish checks.
-- Paste ONE block at a time into the Supabase SQL editor and run it.
-- Every block ends by raising "RESULT ..." on purpose: the editor shows it as
-- a red message, and that also undoes everything the block did.
-- Nothing in this file leaves any change in the database.
--
-- W0 runs BEFORE the migration; the same block again right after it is W1.
-- W2-W5 need the migration. W5 uses the 17d test user factory.test@alloy.test.
--
-- The worked example (Samer's): material at 120.000 per metre; upstand 60 mm,
-- cladding 570 mm, overhang 20 mm, depth 600 mm.
--   hob cabinet 900 + base 600, both marked cladding  -> 1500 x 570 / 600 = 1.425 -> 1.43 m = 171.600
--   sink cabinet 800 + base 450, both marked upstand  -> 1250 x  60 / 600 = 0.125 -> 0.13 m =  15.600
--   work surface 2750 x 600 / 600 = 2.75 m                                                 = 330.000
--   countertop 517.200 | cabinets 4 x 100 + tall unit 300 = 700.000 | subtotal 1217.200

-- ===== W0 (BEFORE the migration) and W1 (AFTER): no quotation total moved ====
do $$
declare n int; t numeric; h text;
begin
  select count(*), coalesce(sum(q.total_jod), 0),
         md5(coalesce(string_agg(concat_ws('|', q.code, q.status, q.subtotal_jod, q.discount_jod, q.tax_jod, q.total_jod), ';'
             order by q.code), ''))
    into n, t, h
  from quotations q;
  raise exception 'RESULT W0/W1 -> quotations % | sum of totals % | fingerprint %', n, t, h;
end $$;

-- ===== W2: the worked example ================================================
-- Wanted: heights upstand 60.0 cladding 570.0
--         | parts [Work surface (worked out) - x - = 2.75 m 330.000] [Upstand (worked out) 1250.0 x 60.0 = 0.13 m 15.600] [Wall cladding (worked out) 1500.0 x 570.0 = 1.43 m 171.600]
--         | countertop lines 3, of them with a wall finish 0 | subtotal 1217.200
do $$
declare v_client uuid; v_q uuid; v_m uuid; v_b uuid; x record; parts text := ''; blk record; n1 int; n2 int;
begin
  insert into clients (full_name, phone) values ('TEST client 21e', '0790000000') returning id into v_client;
  insert into countertop_materials (name_en, price_unit, cost_jod, price_jod) values ('TEST quartz', 'lm', 70, 120) returning id into v_m;
  insert into quotations (client_id, tax_pct) values (v_client, 16) returning id into v_q;
  insert into quotation_items (quotation_id, description, qty, unit_price_jod, section, width_mm, height_mm, depth_mm, has_countertop, wall_finish, sort_order) values
    (v_q, 'TEST hob 900',  1, 100, 'Kitchen', 900, 880, 580, true, 'cladding', 1),
    (v_q, 'TEST base 600', 1, 100, 'Kitchen', 600, 880, 580, true, 'cladding', 2),
    (v_q, 'TEST sink 800', 1, 100, 'Kitchen', 800, 880, 580, true, 'upstand', 3),
    (v_q, 'TEST base 450', 1, 100, 'Kitchen', 450, 880, 580, true, 'upstand', 4),
    (v_q, 'TEST tall',     1, 300, 'Kitchen', 600, 2100, 580, false, 'none', 5);
  v_b := quotation_set_countertop(v_q, 'Kitchen', v_m);
  select * into blk from quotation_countertops where id = v_b;
  for x in select * from quotation_countertop_parts where countertop_id = v_b order by sort_order, kind loop
    parts := parts || ' [' || x.label_en || case when x.auto then ' (worked out)' else '' end || ' '
                   || coalesce(x.length_mm::text, '-') || ' x ' || coalesce(x.width_mm::text, '-') || ' = '
                   || x.metres || ' m ' || x.amount_jod || ']';
  end loop;
  select count(*) into n1 from quotation_items where quotation_id = v_q and price_source = 'countertop';
  select count(*) into n2 from quotation_items where quotation_id = v_q and price_source = 'countertop' and wall_finish <> 'none';
  raise exception 'RESULT W2 -> heights upstand % cladding % | parts% | countertop lines %, of them with a wall finish % | subtotal %',
    blk.upstand_height_mm, blk.cladding_height_mm, parts, n1, n2, (select subtotal_jod from quotations where id = v_q);
end $$;

-- ===== W3: cabinets and heights change; a typed part beside the worked-out one
-- base 450 loses its upstand (800 x 100 after the height change -> 0.14 m = 16.800);
-- cladding height 600 (1500 x 600 / 600 = 1.50 m = 180.000); a typed cladding 1000 x 570 (0.95 m = 114.000);
-- then the sink cabinet loses its upstand too: the worked-out upstand part goes.
-- Wanted: (* = worked out) parts [top* 2.75 m 330.000] [upstand* 0.14 m 16.800] [cladding* 1.50 m 180.000] [cladding 0.95 m 114.000]
--         | subtotal 1040.800 | no upstand cabinet left: parts [top* 2.75 m] [cladding* 1.50 m] [cladding 0.95 m]
--         | subtotal 1024.000
do $$
declare v_client uuid; v_q uuid; v_m uuid; v_b uuid; x record; p1 text := ''; p2 text := ''; t1 numeric; t2 numeric;
begin
  insert into clients (full_name, phone) values ('TEST client 21e', '0790000000') returning id into v_client;
  insert into countertop_materials (name_en, price_unit, cost_jod, price_jod) values ('TEST quartz', 'lm', 70, 120) returning id into v_m;
  insert into quotations (client_id, tax_pct) values (v_client, 16) returning id into v_q;
  insert into quotation_items (quotation_id, description, qty, unit_price_jod, section, width_mm, height_mm, depth_mm, has_countertop, wall_finish, sort_order) values
    (v_q, 'TEST hob 900',  1, 100, 'Kitchen', 900, 880, 580, true, 'cladding', 1),
    (v_q, 'TEST base 600', 1, 100, 'Kitchen', 600, 880, 580, true, 'cladding', 2),
    (v_q, 'TEST sink 800', 1, 100, 'Kitchen', 800, 880, 580, true, 'upstand', 3),
    (v_q, 'TEST base 450', 1, 100, 'Kitchen', 450, 880, 580, true, 'upstand', 4);
  v_b := quotation_set_countertop(v_q, 'Kitchen', v_m);

  update quotation_items set wall_finish = 'none' where quotation_id = v_q and description = 'TEST base 450';
  update quotation_countertops set cladding_height_mm = 600, upstand_height_mm = 100 where id = v_b;
  insert into quotation_countertop_parts (countertop_id, kind, length_mm, width_mm, sort_order) values (v_b, 'cladding', 1000, 570, 5);
  for x in select * from quotation_countertop_parts where countertop_id = v_b order by sort_order, kind loop
    p1 := p1 || ' [' || x.kind || case when x.auto then '*' else '' end || ' ' || x.metres || ' m ' || x.amount_jod || ']';
  end loop;
  select subtotal_jod into t1 from quotations where id = v_q;

  update quotation_items set wall_finish = 'none' where quotation_id = v_q and description = 'TEST sink 800';
  for x in select * from quotation_countertop_parts where countertop_id = v_b order by sort_order, kind loop
    p2 := p2 || ' [' || x.kind || case when x.auto then '*' else '' end || ' ' || x.metres || ' m]';
  end loop;
  select subtotal_jod into t2 from quotations where id = v_q;
  raise exception 'RESULT W3 -> (* = worked out) parts% | subtotal % | no upstand cabinet left: parts% | subtotal %', p1, t1, p2, t2;
end $$;

-- ===== W4: what the app cannot do; revision; frozen once sent ================
-- Wanted: worked-out cladding after the app's edit: TEST splash 900.0 x 570.0 qty 1.00 worked out true = 0.86 m
--         | remove it REFUSED | upstand typed in as worked out: kept as worked out 0 | unknown finish REFUSED
--         | subtotal 318.400
--         | revision 318.400 with top* 0.90, upstand 0.06, cladding* 0.86, its cabinet marked cladding
--         | sent: change a finish REFUSED | sent: change a height REFUSED
do $$
declare v_client uuid; v_q uuid; v_r uuid; v_m uuid; v_b uuid; x record; res text := ''; n int; a record; t1 numeric; rp text;
begin
  insert into clients (full_name, phone) values ('TEST client 21e', '0790000000') returning id into v_client;
  insert into countertop_materials (name_en, price_unit, cost_jod, price_jod) values ('TEST quartz', 'lm', 70, 120) returning id into v_m;
  insert into quotations (client_id, tax_pct) values (v_client, 16) returning id into v_q;
  insert into quotation_items (quotation_id, description, qty, unit_price_jod, section, width_mm, height_mm, depth_mm, has_countertop, wall_finish) values
    (v_q, 'TEST hob 900', 1, 100, 'Kitchen', 900, 880, 580, true, 'cladding');
  v_b := quotation_set_countertop(v_q, 'Kitchen', v_m);

  -- the app tries to resize the worked-out cladding, turn it into a typed part, and relabel it
  update quotation_countertop_parts set length_mm = 1, width_mm = 1, qty = 9, auto = false, label_en = 'TEST splash'
   where countertop_id = v_b and kind = 'cladding';
  select * into a from quotation_countertop_parts where countertop_id = v_b and kind = 'cladding';
  res := 'worked-out cladding after the app''s edit: ' || a.label_en || ' ' || a.length_mm || ' x ' || a.width_mm
      || ' qty ' || a.qty || ' worked out ' || a.auto || ' = ' || a.metres || ' m';
  begin delete from quotation_countertop_parts where countertop_id = v_b and kind = 'cladding';
        res := res || ' | remove it ALLOWED (HOLE)';
  exception when others then res := res || ' | remove it REFUSED'; end;
  insert into quotation_countertop_parts (countertop_id, kind, auto, length_mm, width_mm) values (v_b, 'upstand', true, 600, 60);
  select count(*) into n from quotation_countertop_parts where countertop_id = v_b and kind = 'upstand' and auto;
  res := res || ' | upstand typed in as worked out: kept as worked out ' || n;
  begin update quotation_items set wall_finish = 'both' where quotation_id = v_q and price_source <> 'countertop';
        res := res || ' | unknown finish ALLOWED (HOLE)';
  exception when others then res := res || ' | unknown finish REFUSED'; end;
  select subtotal_jod into t1 from quotations where id = v_q;

  v_r := revise_quotation(v_q);
  select string_agg(p.kind || case when p.auto then '*' else '' end || ' ' || p.metres, ', ' order by p.sort_order, p.kind, p.auto desc) into rp
    from quotation_countertop_parts p join quotation_countertops c on c.id = p.countertop_id where c.quotation_id = v_r;
  res := res || ' | subtotal ' || t1 || ' | revision ' || (select subtotal_jod from quotations where id = v_r) || ' with ' || rp
      || ', its cabinet marked ' || (select wall_finish from quotation_items where quotation_id = v_r and price_source <> 'countertop');

  update quotations set status = 'sent' where id = v_q;
  begin update quotation_items set wall_finish = 'none' where quotation_id = v_q and price_source <> 'countertop';
        res := res || ' | sent: change a finish ALLOWED (HOLE)';
  exception when others then res := res || ' | sent: change a finish REFUSED'; end;
  begin update quotation_countertops set cladding_height_mm = 100 where id = v_b;
        res := res || ' | sent: change a height ALLOWED (HOLE)';
  exception when others then res := res || ' | sent: change a height REFUSED'; end;
  raise exception 'RESULT W4 -> %', res;
end $$;

-- ===== W5: an office user through the app's rights ===========================
-- Wanted: office user: no finish 208.000 | cladding 311.200 | upstand instead 218.800 | parts now 2
do $$
declare uid uuid; v_client uuid; v_q uuid; v_m uuid; v_b uuid; t1 numeric; t2 numeric; t3 numeric; n int;
begin
  select id into uid from auth.users where email = 'factory.test@alloy.test';
  if uid is null then raise exception 'SETUP: test user not found'; end if;
  update public.profiles set role = 'sales_manager', is_active = true where id = uid;
  insert into clients (full_name, phone) values ('TEST client 21e', '0790000000') returning id into v_client;
  insert into countertop_materials (name_en, price_unit, cost_jod, price_jod) values ('TEST quartz', 'lm', 70, 120) returning id into v_m;

  perform set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  set local role authenticated;
  insert into public.quotations (client_id, tax_pct) values (v_client, 16) returning id into v_q;
  insert into public.quotation_items (quotation_id, description, qty, unit_price_jod, section, width_mm, height_mm, depth_mm, has_countertop)
    values (v_q, 'TEST hob 900', 1, 100, 'Kitchen', 900, 880, 580, true);
  v_b := public.quotation_set_countertop(v_q, 'Kitchen', v_m);
  select subtotal_jod into t1 from public.quotations where id = v_q;                 -- 100 + 0.90 m
  update public.quotation_items set wall_finish = 'cladding' where quotation_id = v_q and price_source <> 'countertop';
  select subtotal_jod into t2 from public.quotations where id = v_q;                 -- + 900 x 570 -> 0.86 m
  update public.quotation_items set wall_finish = 'upstand' where quotation_id = v_q and price_source <> 'countertop';
  select subtotal_jod into t3 from public.quotations where id = v_q;                 -- + 900 x 60 -> 0.09 m
  select count(*) into n from public.quotation_countertop_parts where countertop_id = v_b;
  raise exception 'RESULT W5 -> office user: no finish % | cladding % | upstand instead % | parts now %', t1, t2, t3, n;
end $$;
