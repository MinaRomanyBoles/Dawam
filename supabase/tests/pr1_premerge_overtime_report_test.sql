BEGIN;
SELECT plan(19);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2',
  'authenticated', 'authenticated', 'premerge-overtime@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', 'Overtime Report');
INSERT INTO public.branches (company_id, id, name) VALUES
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26cccccc-cccc-cccc-cccc-ccccccccccc2', 'Work'),
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26cccccc-cccc-cccc-cccc-ccccccccccc3', 'Late'),
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26cccccc-cccc-cccc-cccc-ccccccccccc4', 'Rest');
INSERT INTO public.employees (company_id, id, employee_code, name) VALUES
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26dddddd-dddd-dddd-dddd-ddddddddddd3', '260003', 'Early Late'),
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26dddddd-dddd-dddd-dddd-ddddddddddd4', '260004', 'T24 Late'),
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26dddddd-dddd-dddd-dddd-ddddddddddd5', '260005', 'Rest Emp');
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason) VALUES
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26eeeeee-eeee-eeee-eeee-eeeeeeeeeee3', '26dddddd-dddd-dddd-dddd-ddddddddddd3', '26cccccc-cccc-cccc-cccc-ccccccccccc2', daterange('2026-03-02', '2026-03-03', '[)'), 'hire'),
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26eeeeee-eeee-eeee-eeee-eeeeeeeeeee4', '26dddddd-dddd-dddd-dddd-ddddddddddd4', '26cccccc-cccc-cccc-cccc-ccccccccccc3', daterange('2026-03-02', '2026-03-03', '[)'), 'hire'),
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26eeeeee-eeee-eeee-eeee-eeeeeeeeeee5', '26dddddd-dddd-dddd-dddd-ddddddddddd5', '26cccccc-cccc-cccc-cccc-ccccccccccc4', daterange('2026-03-07', '2026-03-08', '[)'), 'hire');
INSERT INTO public.schedule_versions (company_id, branch_id, active_dates, week_pattern, timezone) VALUES
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26cccccc-cccc-cccc-cccc-ccccccccccc2', daterange('2026-03-01', NULL, '[)'), '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"}}'::jsonb, 'Africa/Cairo'),
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26cccccc-cccc-cccc-cccc-ccccccccccc3', daterange('2026-03-01', NULL, '[)'), '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"}}'::jsonb, 'Africa/Cairo'),
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26cccccc-cccc-cccc-cccc-ccccccccccc4', daterange('2026-03-01', NULL, '[)'), '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"}}'::jsonb, 'Africa/Cairo');

CREATE TEMP TABLE ot_shift AS
SELECT (private.ensure_shift('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26dddddd-dddd-dddd-dddd-ddddddddddd3', private.cairo_ts('2026-03-02', '12:00'))).*;
CREATE TEMP TABLE t24_shift AS
SELECT (private.ensure_shift('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26dddddd-dddd-dddd-dddd-ddddddddddd4', private.cairo_ts('2026-03-02', '12:00'))).*;
CREATE TEMP TABLE rest_shift AS
SELECT (private.ensure_shift('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26dddddd-dddd-dddd-dddd-ddddddddddd5', private.cairo_ts('2026-03-07', '12:00'))).*;
GRANT SELECT ON ot_shift TO authenticated;
GRANT SELECT ON t24_shift TO authenticated;
GRANT SELECT ON rest_shift TO authenticated;

INSERT INTO public.punches (company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason) VALUES
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26dddddd-dddd-dddd-dddd-ddddddddddd3', '26cccccc-cccc-cccc-cccc-ccccccccccc2', '26eeeeee-eeee-eeee-eeee-eeeeeeeeeee3', (SELECT id FROM ot_shift), 'IN', private.cairo_ts('2026-03-02', '08:30'), 'manual', '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', 'early in'),
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26dddddd-dddd-dddd-dddd-ddddddddddd3', '26cccccc-cccc-cccc-cccc-ccccccccccc2', '26eeeeee-eeee-eeee-eeee-eeeeeeeeeee3', (SELECT id FROM ot_shift), 'OUT', private.cairo_ts('2026-03-02', '17:15'), 'manual', '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', 'late out'),
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26dddddd-dddd-dddd-dddd-ddddddddddd4', '26cccccc-cccc-cccc-cccc-ccccccccccc3', '26eeeeee-eeee-eeee-eeee-eeeeeeeeeee4', (SELECT id FROM t24_shift), 'IN', private.cairo_ts('2026-03-02', '08:00'), 'manual', '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', 'pre in'),
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26dddddd-dddd-dddd-dddd-ddddddddddd4', '26cccccc-cccc-cccc-cccc-ccccccccccc3', '26eeeeee-eeee-eeee-eeee-eeeeeeeeeee4', (SELECT id FROM t24_shift), 'OUT', private.cairo_ts('2026-03-02', '08:30'), 'manual', '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', 'pre out'),
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26dddddd-dddd-dddd-dddd-ddddddddddd4', '26cccccc-cccc-cccc-cccc-ccccccccccc3', '26eeeeee-eeee-eeee-eeee-eeeeeeeeeee4', (SELECT id FROM t24_shift), 'IN', private.cairo_ts('2026-03-02', '09:20'), 'manual', '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', 'late return'),
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26dddddd-dddd-dddd-dddd-ddddddddddd4', '26cccccc-cccc-cccc-cccc-ccccccccccc3', '26eeeeee-eeee-eeee-eeee-eeeeeeeeeee4', (SELECT id FROM t24_shift), 'OUT', private.cairo_ts('2026-03-02', '17:00'), 'manual', '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', 'end out'),
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26dddddd-dddd-dddd-dddd-ddddddddddd5', '26cccccc-cccc-cccc-cccc-ccccccccccc4', '26eeeeee-eeee-eeee-eeee-eeeeeeeeeee5', (SELECT id FROM rest_shift), 'IN', private.cairo_ts('2026-03-07', '10:00'), 'manual', '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', 'rest in'),
('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '26dddddd-dddd-dddd-dddd-ddddddddddd5', '26cccccc-cccc-cccc-cccc-ccccccccccc4', '26eeeeee-eeee-eeee-eeee-eeeeeeeeeee5', (SELECT id FROM rest_shift), 'OUT', private.cairo_ts('2026-03-07', '12:00'), 'manual', '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', 'rest out');

SELECT private.rebuild_shift('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', (SELECT id FROM ot_shift));
SELECT private.rebuild_shift('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', (SELECT id FROM t24_shift));
SELECT private.rebuild_shift('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', (SELECT id FROM rest_shift));

SELECT set_config('request.jwt.claims', '{"sub":"26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.resolve_review(
      '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2',
      (SELECT id FROM public.reviews WHERE shift_id = (SELECT id FROM t24_shift) AND kind = 'late_manual' AND status = 'open' LIMIT 1),
      '{"late_us":1200000000}'::jsonb,
      'manager late decision'
    )$$,
  'T24 late return is decided before report totals are frozen'
);
RESET ROLE;
SELECT private.rebuild_shift('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', (SELECT id FROM t24_shift));

SELECT is((SELECT recorded FROM public.operational_days WHERE shift_id = (SELECT id FROM ot_shift)), 31500000000::bigint, '08:30-17:15 recorded 8:45');
SELECT is((SELECT inside FROM public.operational_days WHERE shift_id = (SELECT id FROM ot_shift)), 28800000000::bigint, '08:30-17:15 inside 8:00');
SELECT is((SELECT before_shift FROM public.operational_days WHERE shift_id = (SELECT id FROM ot_shift)), 1800000000::bigint, '08:30-17:15 overtime before shift 0:30');
SELECT is((SELECT after_shift FROM public.operational_days WHERE shift_id = (SELECT id FROM ot_shift)), 900000000::bigint, '08:30-17:15 overtime after shift 0:15');
SELECT is((SELECT shortfall FROM public.operational_days WHERE shift_id = (SELECT id FROM ot_shift)), 0::bigint, 'overtime is not subtracted from shortfall');
SELECT is((SELECT before_shift FROM public.operational_days WHERE shift_id = (SELECT id FROM t24_shift)), 1800000000::bigint, 'T24 keeps 0:30 before the shift');
SELECT is((SELECT recorded FROM public.operational_days WHERE shift_id = (SELECT id FROM t24_shift)), 29400000000::bigint, 'T24 recorded 8:10');
SELECT is((SELECT inside FROM public.operational_days WHERE shift_id = (SELECT id FROM t24_shift)), 27600000000::bigint, 'T24 inside 7:40');
SELECT is((SELECT shortfall FROM public.operational_days WHERE shift_id = (SELECT id FROM t24_shift)), 1200000000::bigint, 'T24 shortfall 0:20 is not reduced by pre-shift overtime');
SELECT is((SELECT off_day FROM public.operational_days WHERE shift_id = (SELECT id FROM rest_shift)), 7200000000::bigint, 'rest-day hours stay in off_day');
SELECT is((SELECT coalesce(after_shift, 0) FROM public.operational_days WHERE shift_id = (SELECT id FROM rest_shift)), 0::bigint, 'rest-day hours are not stored as after_shift overtime');

SELECT is(
  (SELECT count(*)::int FROM public.report_runs WHERE company_id = '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'),
  0,
  'reports are not generated automatically from attendance'
);

SET LOCAL ROLE authenticated;
SELECT ok(
  (public.refresh_report('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', 'days', '{"employee_id":"26dddddd-dddd-dddd-dddd-ddddddddddd3","from":"2026-03-02","to":"2026-03-02"}'::jsonb, '26000000-0000-0000-0000-000000000001')->>'ok')::boolean,
  'daily report refresh succeeds for the overtime day'
);
SELECT is(
  (SELECT (payload->>'before_shift')::bigint FROM public.report_rows WHERE company_id = '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2' AND payload->>'employee_code' = '260003' ORDER BY row_no LIMIT 1),
  1800000000::bigint,
  'daily report payload includes overtime before the shift'
);
SELECT is(
  (SELECT (payload->>'after_shift')::bigint FROM public.report_rows WHERE company_id = '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2' AND payload->>'employee_code' = '260003' ORDER BY row_no LIMIT 1),
  900000000::bigint,
  'daily report payload includes overtime after the shift'
);

SELECT ok(
  (public.refresh_report('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', 'summary', '{"employee_id":"26dddddd-dddd-dddd-dddd-ddddddddddd3","from":"2026-03-02","to":"2026-03-02"}'::jsonb, '26000000-0000-0000-0000-000000000002')->>'ok')::boolean,
  'summary report refresh succeeds for the overtime employee'
);
SELECT is(
  (SELECT (payload->>'before_shift')::bigint FROM public.report_rows rr JOIN public.report_runs ru ON ru.id = rr.run_id WHERE ru.company_id = '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2' AND ru.report_type = 'summary' AND payload->>'employee_code' = '260003' LIMIT 1),
  1800000000::bigint,
  'summary report payload includes overtime before the shift'
);

CREATE TEMP TABLE ot_csv AS
SELECT public.export_csv(
  '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2',
  (SELECT id FROM public.report_runs WHERE company_id = '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2' AND report_type = 'days' ORDER BY calculated_at DESC LIMIT 1),
  '{"employee_id":"26dddddd-dddd-dddd-dddd-ddddddddddd3","from":"2026-03-02","to":"2026-03-02"}'::jsonb
) AS body;
SELECT ok(
  (SELECT body LIKE '%before_shift%' AND body LIKE '%after_shift%' AND body LIKE '%off_day%' FROM ot_csv),
  'CSV headers keep before_shift, after_shift, and off_day separate'
);

SELECT * FROM finish();
ROLLBACK;
