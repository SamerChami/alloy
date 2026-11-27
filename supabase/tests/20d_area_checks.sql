-- Stage 20d-1 area checks.
-- Paste ONE block at a time into the Supabase SQL editor and run it.
-- Every block ends by raising "RESULT ..." on purpose: the editor shows it as
-- a red message, and that also undoes everything the block did.
-- Nothing in this file leaves any change in the database (not even a used
-- quotation number).
--
-- A0 runs BEFORE the migration; the same block again right after it is A1.
-- A2-A8 need the migration.
-- A7 uses the 17d test user  factory.test@alloy.test  (may stay deactivated).
--
-- The worked example used in A3-A6 (tax 16 %):
--   Kitchen:  Cabinets 2 x 19.500 = 39.000, Countertop 120.000  -> 159.000, area discount 10 % = 15.900, net 143.100
--   Bedroom:  Cabinets 1000.333, Handles 333.333                -> 1333.666, area discount 50.000,     net 1283.666
--   no area:  Cabinets 3 x 7.250                                -> 21.750,                             net 21.750
--   subtotal 1448.516 | discount on the whole 100.000 | tax (1348.516 x 16 %) 215.763 | total 1564.279

-- ===== A0 (BEFORE the migration) and A1 (AFTER): no quotation total moved ====
-- Run A0 before applying, keep the line it prints. Run the SAME block again
-- after applying: the two lines must be identical, letter for letter.
do $$
declare n int; t numeric; h text;
begin
  select count(*), coalesce(sum(q.total_jod), 0),
         md5(coalesce(string_agg(concat_ws('|', q.code, q.status, q.subtotal_jod, q.discount_jod, q.tax_jod, q.total_jod), ';'
             order by q.code), ''))
    into n, t, h
  from quotations q;
  raise exception 'RESULT A0/A1 -> quotations % | sum of totals % | fingerprint %', n, t, h;
end $$;

-- ===== A2: every existing quotation got its areas, and they add up ==========
-- Wanted: quotations with lines but no area 0 | area nets differ from the subtotal 0
--         | category amounts differ from the area subtotal 0 | lines with no category 0
do $$
declare a int; b int; c int; d int;
begin
  select count(*) into a from quotations q
   where exists (select 1 from quotation_items i where i.quotation_id = q.id)
     and not exists (select 1 from quotation_areas x where x.quotation_id = q.id);
  select count(*) into b from quotations q
   where q.subtotal_jod <> (select coalesce(sum(x.net_jod), 0) from quotation_areas x where x.quotation_id = q.id);
  select count(*) into c from quotation_areas x
   where x.subtotal_jod <> (select coalesce(sum(r.amount_jod), 0) from quotation_area_categories r
                            where r.quotation_id = x.quotation_id and r.area = x.name);
  select count(*) into d from quotation_items where category is null or btrim(category) = '';
  raise exception 'RESULT A2 -> quotations with lines but no area % | area nets differ from the subtotal % | category amounts differ from the area subtotal % | lines with no category %',
    a, b, c, d;
end $$;

-- ===== A3: the worked example; the app cannot set an amount ==================
-- Wanted: subtotal 1448.516 | area discounts 65.900 | discount 100.000 | tax 215.763 | total 1564.279
--         | areas [ 21.750/0.000/21.750] [Bedroom 1333.666/50.000/1283.666] [Kitchen 159.000/15.900/143.100]
--         | rows [/Cabinets 21.750] [Bedroom/Cabinets 1000.333] [Bedroom/Handles 333.333] [Kitchen/Cabinets 39.000] [Kitchen/Countertop 120.000]
--         | Countertop text "Countertop" / "سطح العمل" | Handles text none
do $$
declare v_client uuid; v_q uuid; r record; res text := ''; rows text := ''; x record; t1 text; t2 text;
begin
  insert into clients (full_name, phone) values ('TEST client 20d', '0790000000') returning id into v_client;
  insert into quotations (client_id, tax_pct) values (v_client, 16) returning id into v_q;
  insert into quotation_items (quotation_id, description, qty, unit_price_jod, section, category) values
    (v_q, 'TEST base',  2, 19.5,     ' Kitchen', null),
    (v_q, 'TEST top',   1, 120,      'Kitchen',  'Countertop'),
    (v_q, 'TEST loose', 3, 7.25,     null,       '  '),
    (v_q, 'TEST robe',  1, 1000.333, 'Bedroom',  'Cabinets'),
    (v_q, 'TEST pulls', 1, 333.333,  'Bedroom',  'Handles');
  update quotation_areas set discount_kind = 'percent', discount_value = 10
   where quotation_id = v_q and name = 'Kitchen';
  -- the app tries to type the amounts too: they must be ignored
  update quotation_areas set discount_kind = 'amount', discount_value = 50,
         subtotal_jod = 1, discount_jod = 1, net_jod = 1, line_count = 99
   where quotation_id = v_q and name = 'Bedroom';
  update quotation_area_categories set amount_jod = 1 where quotation_id = v_q;
  update quotations set discount_kind = 'amount', discount_value = 100, area_discount_jod = 1 where id = v_q;

  select * into r from quotations where id = v_q;
  for x in select * from quotation_areas where quotation_id = v_q order by sort_order loop
    res := res || ' [' || x.name || ' ' || x.subtotal_jod || '/' || x.discount_jod || '/' || x.net_jod || ']';
  end loop;
  for x in select * from quotation_area_categories where quotation_id = v_q order by area, category loop
    rows := rows || ' [' || x.area || '/' || x.category || ' ' || x.amount_jod || ']';
  end loop;
  select '"' || includes_en || '" / "' || includes_ar || '"' into t1
    from quotation_area_categories where quotation_id = v_q and category = 'Countertop';
  select coalesce(includes_en, 'none') into t2
    from quotation_area_categories where quotation_id = v_q and category = 'Handles';
  raise exception 'RESULT A3 -> subtotal % | area discounts % | discount % | tax % | total % | areas% | rows% | Countertop text % | Handles text %',
    r.subtotal_jod, r.area_discount_jod, r.discount_jod, r.tax_jod, r.total_jod, res, rows, t1, t2;
end $$;

-- ===== A4: printed one area at a time, the parts add up to the whole =========
-- Wanted: [ net 21.750 share 1.502 tax 3.240 total 23.488] [Bedroom net 1283.666 share 88.619 tax 191.208 total 1386.255]
--         [Kitchen net 143.100 share 9.879 tax 21.315 total 154.536]
--         | parts add up to discount 100.000 tax 215.763 total 1564.279 | quotation says 100.000 215.763 1564.279
--         | with 7 % on the whole: parts 101.396 215.539 1562.659 | quotation says 101.396 215.539 1562.659
do $$
declare v_client uuid; v_q uuid; r record; res text := ''; x record; s record; s2 record; r2 record;
begin
  insert into clients (full_name, phone) values ('TEST client 20d', '0790000000') returning id into v_client;
  insert into quotations (client_id, tax_pct, discount_kind, discount_value) values (v_client, 16, 'amount', 100) returning id into v_q;
  insert into quotation_items (quotation_id, description, qty, unit_price_jod, section, category) values
    (v_q, 'TEST base',  2, 19.5,     'Kitchen', 'Cabinets'),
    (v_q, 'TEST top',   1, 120,      'Kitchen', 'Countertop'),
    (v_q, 'TEST loose', 3, 7.25,     null,      'Cabinets'),
    (v_q, 'TEST robe',  1, 1000.333, 'Bedroom', 'Cabinets'),
    (v_q, 'TEST pulls', 1, 333.333,  'Bedroom', 'Handles');
  update quotation_areas set discount_kind = 'percent', discount_value = 10 where quotation_id = v_q and name = 'Kitchen';
  update quotation_areas set discount_value = 50 where quotation_id = v_q and name = 'Bedroom';
  for x in select * from quotation_area_totals(v_q) loop
    res := res || ' [' || x.area || ' net ' || x.net_jod || ' share ' || x.share_discount_jod
               || ' tax ' || x.tax_jod || ' total ' || x.total_jod || ']';
  end loop;
  select sum(share_discount_jod) d, sum(tax_jod) t, sum(total_jod) tot into s from quotation_area_totals(v_q);
  select * into r from quotations where id = v_q;
  update quotations set discount_kind = 'percent', discount_value = 7 where id = v_q;
  select sum(share_discount_jod) d, sum(tax_jod) t, sum(total_jod) tot into s2 from quotation_area_totals(v_q);
  select * into r2 from quotations where id = v_q;
  raise exception 'RESULT A4 ->% | parts add up to discount % tax % total % | quotation says % % % | with 7 %% on the whole: parts % % % | quotation says % % %',
    res, s.d, s.t, s.tot, r.discount_jod, r.tax_jod, r.total_jod,
    s2.d, s2.t, s2.tot, r2.discount_jod, r2.tax_jod, r2.total_jod;
end $$;

-- ===== A5: rename an area; a revision copies areas, discounts and texts ======
-- Wanted: after rename [General 21.750 amount 0.000] [Bedroom 1283.666 amount 50.000] [Main kitchen 143.100 percent 10.000]
--         | lines in Kitchen 0, in Main kitchen 2 | total unchanged 1564.279
--         | rename onto an existing area REFUSED | direct rename REFUSED
--         | revision -R2 total 1564.279 areas 3 text "My countertop text" payment "TEST terms"
do $$
declare v_client uuid; v_q uuid; v_r uuid; r record; res text := ''; x record; a int; b int; msg text := ''; txt text;
begin
  insert into clients (full_name, phone) values ('TEST client 20d', '0790000000') returning id into v_client;
  insert into quotations (client_id, tax_pct, discount_kind, discount_value, payment_terms_en)
    values (v_client, 16, 'amount', 100, 'TEST terms') returning id into v_q;
  insert into quotation_items (quotation_id, description, qty, unit_price_jod, section, category) values
    (v_q, 'TEST base',  2, 19.5,     'Kitchen', 'Cabinets'),
    (v_q, 'TEST top',   1, 120,      'Kitchen', 'Countertop'),
    (v_q, 'TEST loose', 3, 7.25,     null,      'Cabinets'),
    (v_q, 'TEST robe',  1, 1000.333, 'Bedroom', 'Cabinets'),
    (v_q, 'TEST pulls', 1, 333.333,  'Bedroom', 'Handles');
  update quotation_areas set discount_kind = 'percent', discount_value = 10 where quotation_id = v_q and name = 'Kitchen';
  update quotation_areas set discount_value = 50 where quotation_id = v_q and name = 'Bedroom';
  update quotation_area_categories set includes_en = 'My countertop text' where quotation_id = v_q and category = 'Countertop';

  perform quotation_rename_area(v_q, 'Kitchen', ' Main kitchen ');
  perform quotation_rename_area(v_q, null, 'General');
  for x in select * from quotation_areas where quotation_id = v_q order by sort_order loop
    res := res || ' [' || x.name || ' ' || x.net_jod || ' ' || x.discount_kind || ' ' || x.discount_value || ']';
  end loop;
  select count(*) filter (where section = 'Kitchen'), count(*) filter (where section = 'Main kitchen')
    into a, b from quotation_items where quotation_id = v_q;
  select * into r from quotations where id = v_q;
  begin perform quotation_rename_area(v_q, 'General', 'Bedroom');
        msg := 'rename onto an existing area ALLOWED (HOLE)';
  exception when others then msg := 'rename onto an existing area REFUSED'; end;
  begin update quotation_areas set name = 'X' where quotation_id = v_q and name = 'Bedroom';
        msg := msg || ' | direct rename ALLOWED (HOLE)';
  exception when others then msg := msg || ' | direct rename REFUSED'; end;

  v_r := revise_quotation(v_q);
  select includes_en into txt from quotation_area_categories where quotation_id = v_r and category = 'Countertop';
  select count(*) into a from quotation_areas where quotation_id = v_r and line_count > 0;
  select * into x from quotations where id = v_r;
  raise exception 'RESULT A5 -> after rename% | lines in Kitchen %, in Main kitchen % | total unchanged % | % | revision % total % areas % text "%" payment "%"',
    res, (select count(*) from quotation_items where quotation_id = v_q and section = 'Kitchen'), b,
    r.total_jod, msg, right(x.code, 3), x.total_jod, a, txt, x.payment_terms_en;
end $$;

-- ===== A6: a sent quotation is frozen, areas included =========================
-- Wanted: area discount REFUSED | text REFUSED | new area REFUSED | delete row REFUSED | rename REFUSED
--         | payment terms REFUSED | category on a line REFUSED | refresh keeps total 174.000
--         | back to draft: area discount 10 % gives total 162.400
do $$
declare v_client uuid; v_q uuid; res text := ''; r record;
begin
  insert into clients (full_name, phone) values ('TEST client 20d', '0790000000') returning id into v_client;
  insert into quotations (client_id, tax_pct) values (v_client, 16) returning id into v_q;
  insert into quotation_items (quotation_id, description, qty, unit_price_jod, section) values
    (v_q, 'TEST base', 1, 100, 'Kitchen'), (v_q, 'TEST robe', 1, 50, 'Bedroom');
  update quotations set status = 'sent' where id = v_q;

  begin update quotation_areas set discount_value = 10 where quotation_id = v_q and name = 'Kitchen';
        res := 'area discount ALLOWED (HOLE)';
  exception when others then res := 'area discount REFUSED'; end;
  begin update quotation_area_categories set includes_en = 'x' where quotation_id = v_q;
        res := res || ' | text ALLOWED (HOLE)';
  exception when others then res := res || ' | text REFUSED'; end;
  begin insert into quotation_areas (quotation_id, name) values (v_q, 'New');
        res := res || ' | new area ALLOWED (HOLE)';
  exception when others then res := res || ' | new area REFUSED'; end;
  begin delete from quotation_area_categories where quotation_id = v_q;
        res := res || ' | delete row ALLOWED (HOLE)';
  exception when others then res := res || ' | delete row REFUSED'; end;
  begin perform quotation_rename_area(v_q, 'Kitchen', 'K');
        res := res || ' | rename ALLOWED (HOLE)';
  exception when others then res := res || ' | rename REFUSED'; end;
  begin update quotations set payment_terms_en = 'x' where id = v_q;
        res := res || ' | payment terms ALLOWED (HOLE)';
  exception when others then res := res || ' | payment terms REFUSED'; end;
  begin update quotation_items set category = 'Accessories' where quotation_id = v_q;
        res := res || ' | category on a line ALLOWED (HOLE)';
  exception when others then res := res || ' | category on a line REFUSED'; end;
  perform quotation_refresh_areas(v_q);
  select * into r from quotations where id = v_q;
  res := res || ' | refresh keeps total ' || r.total_jod;

  update quotations set status = 'draft' where id = v_q;
  update quotation_areas set discount_kind = 'percent', discount_value = 10 where quotation_id = v_q and name = 'Kitchen';
  select * into r from quotations where id = v_q;
  raise exception 'RESULT A6 -> % | back to draft: area discount 10 %% gives total %', res, r.total_jod;
end $$;

-- ===== A7: a factory worker sees and does nothing here ========================
-- Wanted: reads areas 0 of 1, rows 0 of 1, categories 0 of 3, company 0 of 1 | area change 0 rows
--         | new area REFUSED | new category REFUSED | rename REFUSED | area totals 0 rows
do $$
declare uid uuid; v_client uuid; v_q uuid; a int; b int; c int; d int; n int; res text := '';
begin
  select id into uid from auth.users where email = 'factory.test@alloy.test';
  if uid is null then raise exception 'SETUP: test user not found'; end if;
  update public.profiles set role = 'factory_worker', is_active = true where id = uid;
  insert into clients (full_name, phone) values ('TEST client 20d', '0790000000') returning id into v_client;
  insert into quotations (client_id) values (v_client) returning id into v_q;
  insert into quotation_items (quotation_id, description, unit_price_jod, section) values (v_q, 'TEST line', 50, 'Kitchen');

  perform set_config('request.jwt.claims',
    json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into a from public.quotation_areas where quotation_id = v_q;
  select count(*) into b from public.quotation_area_categories where quotation_id = v_q;
  select count(*) into c from public.quote_categories;
  select count(*) into d from public.company_settings;
  update public.quotation_areas set discount_value = 5 where quotation_id = v_q;
  get diagnostics n = row_count;
  res := 'area change ' || n || ' rows';
  begin insert into public.quotation_areas (quotation_id, name) values (v_q, 'x');
        res := res || ' | new area ALLOWED (HOLE)';
  exception when others then res := res || ' | new area REFUSED'; end;
  begin insert into public.quote_categories (name_en) values ('x');
        res := res || ' | new category ALLOWED (HOLE)';
  exception when others then res := res || ' | new category REFUSED'; end;
  begin perform public.quotation_rename_area(v_q, 'Kitchen', 'K');
        res := res || ' | rename ALLOWED (HOLE)';
  exception when others then res := res || ' | rename REFUSED'; end;
  select count(*) into n from public.quotation_area_totals(v_q);
  res := res || ' | area totals ' || n || ' rows';
  raise exception 'RESULT A7 -> factory worker reads areas % of 1, rows % of 1, categories % of 3, company % of 1 | %', a, b, c, d, res;
end $$;

-- ===== A8: defaults; removing a category row brings the standard text back ===
-- (changed by 20d-3-FIX: a category with no lines left is removed)
-- Wanted: payment "50% on signing, 50% ten days before delivery." | blank category stored as Cabinets
--         | section stored as [Kitchen] | after delete text "Cabinets, end panels, plinth and fillers" amount 80.000
--         | moving the line to Accessories: Cabinets rows 0, Accessories 80.000 (1 lines) | total 92.800
--         | company ALLOY / 040185699
do $$
declare v_client uuid; v_q uuid; r record; l record; x record; n int; c record;
begin
  insert into clients (full_name, phone) values ('TEST client 20d', '0790000000') returning id into v_client;
  insert into quotations (client_id, tax_pct) values (v_client, 16) returning id into v_q;
  insert into quotation_items (quotation_id, description, qty, unit_price_jod, section, category)
    values (v_q, 'TEST base', 1, 80, '  Kitchen ', '');
  select * into r from quotations where id = v_q;
  select * into l from quotation_items where quotation_id = v_q;
  update quotation_area_categories set includes_en = 'changed' where quotation_id = v_q;
  delete from quotation_area_categories where quotation_id = v_q;
  select * into x from quotation_area_categories where quotation_id = v_q and category = 'Cabinets';
  update quotation_items set category = 'Accessories' where quotation_id = v_q;
  select count(*) into n from quotation_area_categories where quotation_id = v_q and category = 'Cabinets';
  select * into c from quotation_area_categories where quotation_id = v_q and category = 'Accessories';
  raise exception 'RESULT A8 -> payment "%" | blank category stored as % | section stored as [%] | after delete text "%" amount % | moving the line to Accessories: Cabinets rows %, Accessories % (% lines) | total % | company % / %',
    r.payment_terms_en, l.category, l.section, x.includes_en, x.amount_jod,
    n, c.amount_jod, c.line_count,
    (select total_jod from quotations where id = v_q),
    (select name_en from company_settings), (select tax_reg_no from company_settings);
end $$;

-- ===== A9 (20d-3-FIX): an area lives only while it has lines ===================
-- Wanted: Kitchen 10 % gives total 106.720 | last line moved out: Kitchen rows 0, total 116.000
--         | name used again: discount 0.000 amount, Arabic name none, comes after Bedroom yes, total 174.000
--         | import replace keeps: discount 10.000 percent, text "My text", Kitchen lines 1, total 52.200
--         | revision: areas 2, total 58.000 | empty area rows 0, empty category rows 0
do $$
declare v_client uuid; v_q uuid; v_r uuid; t1 numeric; t2 numeric; t3 numeric; t4 numeric; n int;
        a record; b record; k record; txt text; kl int; ra int; tr numeric; e1 int; e2 int;
begin
  insert into clients (full_name, phone) values ('TEST client 20d', '0790000000') returning id into v_client;
  insert into quotations (client_id, tax_pct) values (v_client, 16) returning id into v_q;
  insert into quotation_items (quotation_id, description, qty, unit_price_jod, section, sort_order) values
    (v_q, 'TEST base', 1, 80, 'Kitchen', 1), (v_q, 'TEST robe', 1, 20, 'Bedroom', 2);
  update quotation_areas set discount_kind = 'percent', discount_value = 10, name_ar = 'x'
   where quotation_id = v_q and name = 'Kitchen';
  select total_jod into t1 from quotations where id = v_q;

  -- the only Kitchen line moves to Bedroom: the Kitchen row (and its discount) must go
  update quotation_items set section = 'Bedroom' where quotation_id = v_q and description = 'TEST base';
  select count(*) into n from quotation_areas where quotation_id = v_q and name = 'Kitchen';
  select total_jod into t2 from quotations where id = v_q;

  -- Kitchen is used again: a fresh area, no discount, last in the order
  insert into quotation_items (quotation_id, description, qty, unit_price_jod, section, sort_order)
    values (v_q, 'TEST new', 1, 50, 'Kitchen', 3);
  select * into a from quotation_areas where quotation_id = v_q and name = 'Kitchen';
  select * into b from quotation_areas where quotation_id = v_q and name = 'Bedroom';
  select total_jod into t3 from quotations where id = v_q;

  -- "replace this area's lines" in the import keeps the area's discount and text
  update quotation_areas set discount_kind = 'percent', discount_value = 10 where quotation_id = v_q and name = 'Kitchen';
  update quotation_area_categories set includes_en = 'My text' where quotation_id = v_q and area = 'Kitchen';
  delete from quotation_items where quotation_id = v_q and section = 'Bedroom';
  perform quotation_import_items(v_q,
    '[{"item_no":"1","code":"T20D-NOPE","description":"d","width_mm":600,"height_mm":720,"depth_mm":560,"lines":[]}]'::jsonb,
    ' Kitchen ', true);
  update quotation_items set unit_price_jod = 50 where quotation_id = v_q;
  select * into k from quotation_areas where quotation_id = v_q and name = 'Kitchen';
  select includes_en into txt from quotation_area_categories where quotation_id = v_q and area = 'Kitchen';
  select count(*) into kl from quotation_items where quotation_id = v_q and section = 'Kitchen';
  select total_jod into t4 from quotations where id = v_q;

  insert into quotation_items (quotation_id, description, qty, unit_price_jod, section, sort_order)
    values (v_q, 'TEST robe 2', 1, 5, 'Bedroom', 9);
  v_r := revise_quotation(v_q);
  select count(*) into ra from quotation_areas where quotation_id = v_r;
  select total_jod into tr from quotations where id = v_r;
  select count(*) into e1 from quotation_areas where quotation_id in (v_q, v_r) and line_count = 0;
  select count(*) into e2 from quotation_area_categories where quotation_id in (v_q, v_r) and line_count = 0;
  raise exception 'RESULT A9 -> Kitchen 10 %% gives total % | last line moved out: Kitchen rows %, total % | name used again: discount % %, Arabic name %, comes after Bedroom %, total % | import replace keeps: discount % %, text "%", Kitchen lines %, total % | revision: areas %, total % | empty area rows %, empty category rows %',
    t1, n, t2, a.discount_value, a.discount_kind, coalesce(a.name_ar, 'none'),
    case when a.sort_order > b.sort_order then 'yes' else 'NO' end, t3,
    k.discount_value, k.discount_kind, txt, kl, t4, ra, tr, e1, e2;
end $$;
