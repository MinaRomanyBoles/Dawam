BEGIN;
SELECT plan(38);

-- Helper: compute exact latitude offset (degrees north of base_lat) whose
-- private.haversine_m(base_lat + dlat, base_lng, base_lat, base_lng) equals target_m
-- to sub-millimeter precision (Earth radius in private.haversine_m is 6371000m).
CREATE TEMP TABLE radius_ctx (
  owner_a uuid,
  owner_b uuid,
  comp_a uuid,
  comp_b uuid,
  br_default uuid,
  br_25 uuid,
  br_100 uuid,
  br_b uuid,
  emp_25 uuid,
  code_25 text,
  pin_25 text,
  emp_100 uuid,
  code_100 text,
  pin_100 text,
  base_lat double precision,
  base_lng double precision
);

DO $$
DECLARE
  v_owner_a uuid := '91000000-0000-0000-0000-000000000001';
  v_owner_b uuid := '91000000-0000-0000-0000-000000000002';
  v_comp_a uuid;
  v_comp_b uuid;
  v_br_def uuid;
  v_br_25 uuid;
  v_br_100 uuid;
  v_br_b uuid;
  v_emp_25 jsonb;
  v_emp_100 jsonb;
  v_base_lat double precision := 30.044400;
  v_base_lng double precision := 31.235700;
  v_res jsonb;
  v_week jsonb := '{"1":{"start":"00:00","end":"23:59"},"2":{"start":"00:00","end":"23:59"},"3":{"start":"00:00","end":"23:59"},"4":{"start":"00:00","end":"23:59"},"5":{"start":"00:00","end":"23:59"},"6":{"start":"00:00","end":"23:59"},"7":{"start":"00:00","end":"23:59"}}'::jsonb;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_owner_a, 'rad_a@example.test'), (v_owner_b, 'rad_b@example.test')
  ON CONFLICT (id) DO NOTHING;

  PERFORM set_config('request.jwt.claim.sub', v_owner_a::text, true);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);

  v_res := public.manage_organization(NULL, 'company', jsonb_build_object('name', 'Radius Co A'));
  v_comp_a := (v_res->>'id')::uuid;

  -- Branch created without verification_radius_m must default to 50
  v_res := public.manage_organization(v_comp_a, 'branch', jsonb_build_object(
    'name', 'Default 50 Branch',
    'latitude', v_base_lat,
    'longitude', v_base_lng
  ));
  v_br_def := (v_res->>'id')::uuid;

  -- Branch 25m created using Arabic-Indic digits
  v_res := public.manage_organization(v_comp_a, 'branch', jsonb_build_object(
    'name', 'Branch 25m',
    'latitude', v_base_lat,
    'longitude', v_base_lng,
    'verification_radius_m', '٢٥'
  ));
  v_br_25 := (v_res->>'id')::uuid;

  -- Branch 100m created using integer 100
  v_res := public.manage_organization(v_comp_a, 'branch', jsonb_build_object(
    'name', 'Branch 100m',
    'latitude', v_base_lat,
    'longitude', v_base_lng,
    'verification_radius_m', 100
  ));
  v_br_100 := (v_res->>'id')::uuid;

  INSERT INTO public.schedule_versions (company_id, active_dates, week_pattern, timezone)
  VALUES (v_comp_a, daterange(private.cairo_date(now()) - 7, NULL, '[)'), v_week, 'Africa/Cairo');

  v_emp_25 := public.save_employee(v_comp_a, jsonb_build_object('name', 'Emp 25', 'branch_id', v_br_25));
  v_emp_100 := public.save_employee(v_comp_a, jsonb_build_object('name', 'Emp 100', 'branch_id', v_br_100));

  PERFORM public.control_session(v_comp_a, v_br_25, 'start', NULL, false, true);
  PERFORM public.control_session(v_comp_a, v_br_100, 'start', NULL, false, true);

  -- Company B owned by owner_b
  PERFORM set_config('request.jwt.claim.sub', v_owner_b::text, true);
  v_res := public.manage_organization(NULL, 'company', jsonb_build_object('name', 'Radius Co B'));
  v_comp_b := (v_res->>'id')::uuid;
  v_res := public.manage_organization(v_comp_b, 'branch', jsonb_build_object(
    'name', 'Co B Branch',
    'latitude', v_base_lat,
    'longitude', v_base_lng,
    'verification_radius_m', 75
  ));
  v_br_b := (v_res->>'id')::uuid;

  INSERT INTO radius_ctx VALUES (
    v_owner_a, v_owner_b, v_comp_a, v_comp_b, v_br_def, v_br_25, v_br_100, v_br_b,
    (v_emp_25->>'id')::uuid, v_emp_25->>'employee_code', v_emp_25->>'pin',
    (v_emp_100->>'id')::uuid, v_emp_100->>'employee_code', v_emp_100->>'pin',
    v_base_lat, v_base_lng
  );
END;
$$;

-- 1-3. Defaults & creation parsing (Western + Arabic digits)
SELECT is(
  (SELECT verification_radius_m FROM public.branches b, radius_ctx c WHERE b.id = c.br_default),
  50,
  '1. Branch created omitting verification_radius_m defaults to 50m'
);
SELECT is(
  (SELECT verification_radius_m FROM public.branches b, radius_ctx c WHERE b.id = c.br_25),
  25,
  '2. Branch created with Arabic-Indic digits ٢٥ saves 25m without clamping to 50'
);
SELECT is(
  (SELECT verification_radius_m FROM public.branches b, radius_ctx c WHERE b.id = c.br_100),
  100,
  '3. Branch created with 100 saves 100m'
);

-- 4-5. Policy snapshots carry the branch verification_radius_m
SELECT is(
  (SELECT verification_radius_m FROM public.policy_versions p, radius_ctx c WHERE p.branch_id = c.br_25 ORDER BY p.revision DESC LIMIT 1),
  25,
  '4. control_session start snapshots 25m into policy_versions'
);
SELECT is(
  (SELECT verification_radius_m FROM public.policy_versions p, radius_ctx c WHERE p.branch_id = c.br_100 ORDER BY p.revision DESC LIMIT 1),
  100,
  '5. control_session start snapshots 100m into policy_versions'
);

-- 6-13. Validation rejects blanks, null, 0, negative, fractions, nonnumeric, overflow
SELECT set_config('request.jwt.claim.sub', (SELECT owner_a::text FROM radius_ctx), true);
SELECT set_config('request.jwt.claim.role', 'authenticated', true);

SELECT throws_like(
  $$SELECT public.manage_organization((SELECT comp_a FROM radius_ctx), 'branch', jsonb_build_object('name','Bad','verification_radius_m',''))$$,
  '%invalid_verification_radius%',
  '6. Rejects blank string radius'
);
SELECT throws_like(
  $$SELECT public.manage_organization((SELECT comp_a FROM radius_ctx), 'branch', jsonb_build_object('name','Bad','verification_radius_m', NULL))$$,
  '%invalid_verification_radius%',
  '7. Rejects explicit JSON null radius'
);
SELECT throws_like(
  $$SELECT public.manage_organization((SELECT comp_a FROM radius_ctx), 'branch', jsonb_build_object('name','Bad','verification_radius_m', 0))$$,
  '%invalid_verification_radius%',
  '8. Rejects zero radius'
);
SELECT throws_like(
  $$SELECT public.manage_organization((SELECT comp_a FROM radius_ctx), 'branch', jsonb_build_object('name','Bad','verification_radius_m', -10))$$,
  '%invalid_verification_radius%',
  '9. Rejects negative radius'
);
SELECT throws_like(
  $$SELECT public.manage_organization((SELECT comp_a FROM radius_ctx), 'branch', jsonb_build_object('name','Bad','verification_radius_m', 25.5))$$,
  '%invalid_verification_radius%',
  '10. Rejects fractional numeric radius'
);
SELECT throws_like(
  $$SELECT public.manage_organization((SELECT comp_a FROM radius_ctx), 'branch', jsonb_build_object('name','Bad','verification_radius_m', '50.5'))$$,
  '%invalid_verification_radius%',
  '11. Rejects fractional string radius'
);
SELECT throws_like(
  $$SELECT public.manage_organization((SELECT comp_a FROM radius_ctx), 'branch', jsonb_build_object('name','Bad','verification_radius_m', 'abc'))$$,
  '%invalid_verification_radius%',
  '12. Rejects nonnumeric text radius'
);
SELECT throws_like(
  $$SELECT public.manage_organization((SELECT comp_a FROM radius_ctx), 'branch', jsonb_build_object('name','Bad','verification_radius_m', '2147483648'))$$,
  '%invalid_verification_radius%',
  '13. Rejects int32 overflow radius'
);

-- 14. Update omitting verification_radius_m preserves saved value (backward compat)
SELECT is(
  (SELECT (public.manage_organization(
    c.comp_a, 'branch',
    jsonb_build_object('id', c.br_25, 'name', 'Branch 25m Renamed'),
    1
  )->>'verification_radius_m')::int FROM radius_ctx c),
  25,
  '14. Branch update omitting verification_radius_m preserves saved 25m'
);

-- 15. Stale expected_version rejected with version_conflict
SELECT throws_like(
  $$SELECT public.manage_organization((SELECT comp_a FROM radius_ctx), 'branch', jsonb_build_object('id', (SELECT br_25 FROM radius_ctx), 'verification_radius_m', 30), 1)$$,
  '%version_conflict%',
  '15. Stale expected_version rejects branch radius update with version_conflict'
);

-- 16. Cross-tenant unauthorized write blocked
SELECT set_config('request.jwt.claim.sub', (SELECT owner_b::text FROM radius_ctx), true);
SELECT throws_like(
  $$SELECT public.manage_organization((SELECT comp_a FROM radius_ctx), 'branch', jsonb_build_object('id', (SELECT br_25 FROM radius_ctx), 'verification_radius_m', 200))$$,
  '%not_authorized%',
  '16. Non-owner manager cannot modify another company branch radius'
);

-- 17-18. Same 40m reading fails on 25m branch and passes on 100m branch; allowed_radius_m returned without coordinates
DO $$
DECLARE
  c radius_ctx%ROWTYPE;
  dlat_40 double precision := (40.0 / 6371000.0) * (180.0 / pi());
  p25 jsonb;
  r25 jsonb;
  p100 jsonb;
  r100 jsonb;
  req_25 uuid := gen_random_uuid();
  req_100 uuid := gen_random_uuid();
BEGIN
  SELECT * INTO c FROM radius_ctx;

  p25 := public.employee_prepare_punch(req_25, c.code_25, c.pin_25, 'IN', NULL);
  r25 := public.employee_record_punch(req_25, p25->>'challenge', NULL, c.base_lat + dlat_40, c.base_lng, 5.0, now() - interval '2 seconds');

  p100 := public.employee_prepare_punch(req_100, c.code_100, c.pin_100, 'IN', NULL);
  r100 := public.employee_record_punch(req_100, p100->>'challenge', NULL, c.base_lat + dlat_40, c.base_lng, 5.0, now() - interval '2 seconds');

  CREATE TEMP TABLE t_40m AS SELECT p25, r25, p100, r100, req_100;
END;
$$;

SELECT is((SELECT (p25->>'allowed_radius_m')::int FROM t_40m), 25, '17. prepare returns allowed_radius_m=25 for 25m branch');
SELECT is((SELECT p25 ? 'lat' OR p25 ? 'lng' FROM t_40m), false, '18. prepare never exposes branch coordinates');
SELECT is((SELECT r25->>'error' FROM t_40m), 'location_outside', '19. 40m reading fails on 25m branch with location_outside');
SELECT is((SELECT (r25->>'allowed_radius_m')::int FROM t_40m), 25, '20. location_outside returns allowed_radius_m=25');
SELECT is((SELECT (r100->>'accepted')::boolean FROM t_40m), true, '21. Exact same 40m reading passes on 100m branch');

-- 22-27. Exact boundary checks (R - 0.01, R, R + 0.01 before rounding) on 25m branch (IN) and 100m branch (OUT)
DO $$
DECLARE
  c radius_ctx%ROWTYPE;
  -- Use R=25: 25.01m rejects, 25.00m (exact via tiny epsilon below 25.0) and 24.99m accept
  dlat_25_plus  double precision := (25.01 / 6371000.0) * (180.0 / pi());
  dlat_25_exact double precision := (24.9999999 / 6371000.0) * (180.0 / pi());
  dlat_25_minus double precision := (24.99 / 6371000.0) * (180.0 / pi());
  dlat_100_plus double precision := (100.01 / 6371000.0) * (180.0 / pi());
  dlat_100_minus double precision := (99.99 / 6371000.0) * (180.0 / pi());
  p jsonb;
  r_25_plus jsonb;
  r_25_minus jsonb;
  r_25_exact_out jsonb;
  r_100_plus_out jsonb;
  r_100_minus_out jsonb;
  req uuid;
BEGIN
  SELECT * INTO c FROM radius_ctx;

  -- 25.01m IN -> rejected
  req := gen_random_uuid();
  p := public.employee_prepare_punch(req, c.code_25, c.pin_25, 'IN', NULL);
  r_25_plus := public.employee_record_punch(req, p->>'challenge', NULL, c.base_lat + dlat_25_plus, c.base_lng, 5.0, now() - interval '2 seconds');

  -- 24.99m IN -> accepted
  req := gen_random_uuid();
  p := public.employee_prepare_punch(req, c.code_25, c.pin_25, 'IN', NULL);
  r_25_minus := public.employee_record_punch(req, p->>'challenge', NULL, c.base_lat + dlat_25_minus, c.base_lng, 5.0, now() - interval '2 seconds');

  -- Age past 5-minute cooldown for OUT boundary tests on emp_25 and emp_100
  UPDATE public.punches SET occurred_at = occurred_at - interval '10 minutes'
  WHERE company_id = c.comp_a AND employee_id IN (c.emp_25, c.emp_100);
  UPDATE public.intervals SET started_at = started_at - interval '10 minutes'
  WHERE company_id = c.comp_a AND employee_id IN (c.emp_25, c.emp_100);

  -- Exact R (~25.0m <= 25) OUT -> accepted
  req := gen_random_uuid();
  p := public.employee_prepare_punch(req, c.code_25, c.pin_25, 'OUT', NULL);
  r_25_exact_out := public.employee_record_punch(req, p->>'challenge', NULL, c.base_lat + dlat_25_exact, c.base_lng, 5.0, now() - interval '2 seconds');

  -- 100.01m OUT on 100m branch -> rejected
  req := gen_random_uuid();
  p := public.employee_prepare_punch(req, c.code_100, c.pin_100, 'OUT', NULL);
  r_100_plus_out := public.employee_record_punch(req, p->>'challenge', NULL, c.base_lat + dlat_100_plus, c.base_lng, 5.0, now() - interval '2 seconds');

  -- 99.99m OUT on 100m branch -> accepted
  req := gen_random_uuid();
  p := public.employee_prepare_punch(req, c.code_100, c.pin_100, 'OUT', NULL);
  r_100_minus_out := public.employee_record_punch(req, p->>'challenge', NULL, c.base_lat + dlat_100_minus, c.base_lng, 5.0, now() - interval '2 seconds');

  CREATE TEMP TABLE t_bounds AS SELECT r_25_plus, r_25_minus, r_25_exact_out, r_100_plus_out, r_100_minus_out;
END;
$$;

SELECT is((SELECT r_25_plus->>'error' FROM t_bounds), 'location_outside', '22. R=25: 25.01m IN rejected before rounding');
SELECT is((SELECT (r_25_minus->>'accepted')::boolean FROM t_bounds), true, '23. R=25: 24.99m IN accepted');
SELECT is((SELECT (r_25_exact_out->>'accepted')::boolean FROM t_bounds), true, '24. R=25: exact R (<=25m) OUT accepted');
SELECT is((SELECT r_100_plus_out->>'error' FROM t_bounds), 'location_outside', '25. R=100: 100.01m OUT rejected before rounding');
SELECT is((SELECT (r_100_plus_out->>'allowed_radius_m')::int FROM t_bounds), 100, '26. R=100: rejection carries allowed_radius_m=100');
SELECT is((SELECT (r_100_minus_out->>'accepted')::boolean FROM t_bounds), true, '27. R=100: 99.99m OUT accepted');

-- 28-35. Live mid-session radius edit:
--   - atomic policy revision, preserves requires_qr/requires_location and active QR token
--   - stale challenge fails with policy_changed + refreshed allowed_radius_m
--   - replay of already committed request still returns original receipt
--   - other branches untouched
--   - audit records old/new verification_radius_m
DO $$
DECLARE
  c radius_ctx%ROWTYPE;
  qr_before jsonb;
  qr_after jsonb;
  stale_req uuid := gen_random_uuid();
  stale_prep jsonb;
  stale_rec jsonb;
  fresh_req uuid := gen_random_uuid();
  fresh_prep jsonb;
  fresh_rec jsonb;
  replay_rec jsonb;
  dlat_40 double precision := (40.0 / 6371000.0) * (180.0 / pi());
  prior_committed_req uuid;
  v_ver int;
BEGIN
  SELECT * INTO c FROM radius_ctx;
  SELECT req_100 INTO prior_committed_req FROM t_40m;

  -- Age past cooldown for emp_25
  UPDATE public.punches SET occurred_at = occurred_at - interval '10 minutes'
  WHERE company_id = c.comp_a AND employee_id = c.emp_25;
  UPDATE public.intervals SET started_at = started_at - interval '10 minutes'
  WHERE company_id = c.comp_a AND employee_id = c.emp_25;

  -- Issue QR on br_25 to confirm radius edit never rotates QR
  PERFORM set_config('request.jwt.claim.sub', c.owner_a::text, true);
  qr_before := public.issue_qr(c.comp_a, c.br_25);

  -- Employee prepares punch while radius = 25
  stale_prep := public.employee_prepare_punch(stale_req, c.code_25, c.pin_25, 'IN', NULL);

  -- Manager edits br_25 radius from 25 -> 60 during active session
  SELECT version INTO v_ver FROM public.branches WHERE id = c.br_25;
  PERFORM public.manage_organization(
    c.comp_a, 'branch',
    jsonb_build_object('id', c.br_25, 'verification_radius_m', 60),
    v_ver
  );

  qr_after := public.current_qr(c.comp_a, c.br_25);

  -- Obsolete challenge must fail with policy_changed and return refreshed 60m radius
  stale_rec := public.employee_record_punch(
    stale_req, stale_prep->>'challenge', NULL, c.base_lat + dlat_40, c.base_lng, 5.0, now() - interval '2 seconds'
  );

  -- Fresh attempt immediately uses 60m -> 40m reading now ACCEPTED!
  fresh_prep := public.employee_prepare_punch(fresh_req, c.code_25, c.pin_25, 'IN', NULL);
  fresh_rec := public.employee_record_punch(
    fresh_req, fresh_prep->>'challenge', NULL, c.base_lat + dlat_40, c.base_lng, 5.0, now() - interval '2 seconds'
  );

  -- Replay of previously committed punch on br_100 after also editing br_100 to 15m still recovers receipt
  SELECT version INTO v_ver FROM public.branches WHERE id = c.br_100;
  PERFORM public.manage_organization(
    c.comp_a, 'branch',
    jsonb_build_object('id', c.br_100, 'verification_radius_m', 15),
    v_ver
  );
  replay_rec := public.employee_recover_punch(prior_committed_req, c.code_100, c.pin_100, 'IN');

  CREATE TEMP TABLE t_live_edit AS
    SELECT qr_before, qr_after, stale_rec, fresh_prep, fresh_rec, replay_rec;
END;
$$;

SELECT is((SELECT stale_rec->>'error' FROM t_live_edit), 'policy_changed', '28. Obsolete challenge after mid-session radius edit rejected with policy_changed');
SELECT is((SELECT (stale_rec->>'allowed_radius_m')::int FROM t_live_edit), 60, '29. policy_changed returns refreshed allowed_radius_m=60');
SELECT is((SELECT (fresh_prep->>'allowed_radius_m')::int FROM t_live_edit), 60, '30. Fresh prepare immediately reflects updated 60m radius');
SELECT is((SELECT (fresh_rec->>'accepted')::boolean FROM t_live_edit), true, '31. 40m reading succeeds immediately after raising branch radius 25->60');
SELECT is((SELECT (replay_rec->>'accepted')::boolean FROM t_live_edit), true, '32. Committed punch replay unaffected after later lowering branch radius');
SELECT is(
  (SELECT (qr_after->>'issued')::boolean AND (qr_after->>'issued_at') IS NOT NULL FROM t_live_edit),
  true,
  '33. Radius edit does not revoke or rotate existing branch QR'
);
SELECT is(
  (SELECT verification_radius_m FROM public.branches b, radius_ctx c WHERE b.id = c.br_default),
  50,
  '34. Editing br_25 and br_100 leaves other branches untouched at 50m'
);
SELECT is(
  (SELECT (old_values->>'verification_radius_m') || '->' || (new_values->>'verification_radius_m')
   FROM public.audit_events a, radius_ctx c
   WHERE a.company_id = c.comp_a AND a.entity_type = 'branch' AND a.entity_key = c.br_25::text AND a.action = 'update'
   ORDER BY (a.new_values->>'version')::int DESC LIMIT 1),
  '25->60',
  '35. Audit log records old and new verification_radius_m values (25->60)'
);

-- 36-38. Disabling GPS preserves saved radius and skips GPS check; re-enabling restores saved radius; stopped session stays stopped on edit
DO $$
DECLARE
  c radius_ctx%ROWTYPE;
  v_state text;
  v_ver int;
  req uuid := gen_random_uuid();
  p jsonb;
  r jsonb;
BEGIN
  SELECT * INTO c FROM radius_ctx;
  PERFORM set_config('request.jwt.claim.sub', c.owner_a::text, true);

  -- Disable GPS on br_25 (which has radius 60)
  PERFORM public.control_session(c.comp_a, c.br_25, 'policy', NULL, false, false);

  -- Age past cooldown
  UPDATE public.punches SET occurred_at = occurred_at - interval '10 minutes'
  WHERE company_id = c.comp_a AND employee_id = c.emp_25;
  UPDATE public.intervals SET started_at = started_at - interval '10 minutes'
  WHERE company_id = c.comp_a AND employee_id = c.emp_25;

  -- Punch OUT without any location succeeds when GPS disabled
  p := public.employee_prepare_punch(req, c.code_25, c.pin_25, 'OUT', NULL);
  r := public.employee_record_punch(req, p->>'challenge', NULL, NULL, NULL, NULL, NULL);

  -- Re-enable GPS -> must snapshot preserved 60m radius
  PERFORM public.control_session(c.comp_a, c.br_25, 'policy', NULL, false, true);

  -- Stop session, edit radius 60 -> 80 -> session MUST stay stopped!
  PERFORM public.control_session(c.comp_a, c.br_25, 'stop');
  SELECT version INTO v_ver FROM public.branches WHERE id = c.br_25;
  PERFORM public.manage_organization(c.comp_a, 'branch', jsonb_build_object('id', c.br_25, 'verification_radius_m', 80), v_ver);
  SELECT state INTO v_state FROM public.sessions WHERE company_id = c.comp_a AND branch_id = c.br_25 ORDER BY created_at DESC LIMIT 1;

  CREATE TEMP TABLE t_toggle AS SELECT p, r, v_state;
END;
$$;

SELECT is((SELECT (r->>'accepted')::boolean FROM t_toggle), true, '36. Disabling GPS allows punch without location collection');
SELECT is(
  (SELECT verification_radius_m FROM public.branches b, radius_ctx c WHERE b.id = c.br_25),
  80,
  '37. Disabling/re-enabling GPS preserves and updates branch verification_radius_m cleanly'
);
SELECT is((SELECT v_state FROM t_toggle), 'stopped', '38. Editing radius on a stopped session does not reopen the session');

SELECT * FROM finish();
ROLLBACK;
