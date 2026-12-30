BEGIN;
SELECT plan(32);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES
(
  '00000000-0000-0000-0000-000000000000',
  '18aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'authenticated', 'authenticated', 'recheck-a@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  '18aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2',
  'authenticated', 'authenticated', 'recheck-b@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name) VALUES
('18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '18aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'Recheck A'),
('18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '18aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', 'Recheck B');

INSERT INTO public.branches (company_id, id, name, latitude, longitude, location_required) VALUES
('18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '18cccccc-cccc-cccc-cccc-ccccccccccc1', 'HQ', 30.0444, 31.2357, false),
('18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '18cccccc-cccc-cccc-cccc-ccccccccccc2', 'Annex', 30.05, 31.24, false);

INSERT INTO public.employees (company_id, id, employee_code, name) VALUES
('18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '18dddddd-dddd-dddd-dddd-ddddddddddd1', '881001', 'Mission Emp'),
('18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '18dddddd-dddd-dddd-dddd-ddddddddddd2', '881002', 'Punch Emp'),
('18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '18dddddd-dddd-dddd-dddd-ddddddddddd3', '881003', 'Exempt Emp');

INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason) VALUES
('18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '18eeeeee-eeee-eeee-eeee-eeeeeeeeeee1', '18dddddd-dddd-dddd-dddd-ddddddddddd1', '18cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-03-01', '2026-03-04', '[)'), 'hire'),
('18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '18eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', '18dddddd-dddd-dddd-dddd-ddddddddddd2', '18cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-03-01', '2026-03-04', '[)'), 'hire'),
('18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '18eeeeee-eeee-eeee-eeee-eeeeeeeeeee3', '18dddddd-dddd-dddd-dddd-ddddddddddd3', '18cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-03-01', '2026-03-04', '[)'), 'hire');

INSERT INTO public.schedule_versions (company_id, active_dates, week_pattern, timezone)
VALUES (
  '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', daterange('2026-01-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
);

SELECT set_config('request.jwt.claims', '{"sub":"18aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '18aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', true);
SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.save_exception(
      '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_id":"18dddddd-dddd-dddd-dddd-ddddddddddd1","kind":"mission","workday":"2026-03-02","from_on":"2026-03-02","to_on":"2026-03-02","reason":"mission"}'::jsonb
    )$$,
  'T25 mission is saved through the application command without a shift override'
);

RESET ROLE;
SELECT private.recover_due_work('18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1');

SELECT is(
  (SELECT covered FROM public.operational_days WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd1' AND workday = '2026-03-02'),
  28800000000::bigint,
  'T25 a recovered mission without punches covers eight hours'
);
SELECT is(
  (SELECT recorded FROM public.operational_days WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd1' AND workday = '2026-03-02'),
  0::bigint,
  'T25 a mission without punches records no invented attendance'
);
SELECT is(
  (SELECT shortfall FROM public.operational_days WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd1' AND workday = '2026-03-02'),
  0::bigint,
  'T25 a mission without punches has no shortfall'
);
SELECT is(
  (SELECT count(*)::int FROM public.punches WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd1'),
  0,
  'T25 recovery does not invent punches for a mission'
);

INSERT INTO public.punches (company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason)
SELECT '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '18dddddd-dddd-dddd-dddd-ddddddddddd2', '18cccccc-cccc-cccc-cccc-ccccccccccc1',
       '18eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', s.id, 'IN', private.cairo_ts('2026-03-02', '09:00'), 'manual',
       '18aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'in'
FROM public.shift_instances s
WHERE s.employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd2' AND s.workday = '2026-03-02';

SELECT lives_ok(
  $$SELECT private.materialize_due_day('18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '18dddddd-dddd-dddd-dddd-ddddddddddd2', '2026-03-02')$$,
  'T27 a scheduled day without a complete punch pair still materializes'
);

SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.save_exception(
      '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_id":"18dddddd-dddd-dddd-dddd-ddddddddddd2","kind":"mission","workday":"2026-03-02","reason":"partial"}'::jsonb
    )$$,
  'T25 mission can be added after the shift already exists'
);
RESET ROLE;
SELECT private.rebuild_shift(
  '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  (SELECT id FROM public.shift_instances WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd2' AND workday = '2026-03-02')
);
SELECT is(
  (SELECT recorded FROM public.operational_days WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd2' AND workday = '2026-03-02'),
  0::bigint,
  'T25 mission punches of 09:00 only stay incomplete until an OUT exists'
);
SELECT is(
  (SELECT partial FROM public.operational_days WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd2' AND workday = '2026-03-02'),
  true,
  'T25 a lone mission IN stays partial'
);
SELECT isnt(
  (SELECT covered FROM public.operational_days WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd2' AND workday = '2026-03-02'),
  28800000000::bigint,
  'T25 a lone mission IN does not award eight covered hours'
);
SELECT ok(
  EXISTS (
    SELECT 1 FROM public.reviews r
    JOIN public.shift_instances s ON s.id = r.shift_id
    WHERE s.employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd2'
      AND s.workday = '2026-03-02'
      AND r.status = 'open'
  ),
  'T25 a lone mission IN opens a review'
);

INSERT INTO public.punches (company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason)
SELECT '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '18dddddd-dddd-dddd-dddd-ddddddddddd2', '18cccccc-cccc-cccc-cccc-ccccccccccc1',
       '18eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', s.id, 'OUT', private.cairo_ts('2026-03-02', '11:00'), 'manual',
       '18aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'out'
FROM public.shift_instances s
WHERE s.employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd2' AND s.workday = '2026-03-02';
SELECT private.rebuild_shift(
  '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  (SELECT id FROM public.shift_instances WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd2' AND workday = '2026-03-02')
);
SELECT is(
  (SELECT recorded FROM public.operational_days WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd2' AND workday = '2026-03-02'),
  7200000000::bigint,
  'T25 mission punches 09:00-11:00 record two actual hours'
);
SELECT is(
  (SELECT shortfall FROM public.operational_days WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd2' AND workday = '2026-03-02'),
  21600000000::bigint,
  'T25 mission punches 09:00-11:00 keep a six hour shortfall'
);
SELECT is(
  (SELECT covered FROM public.operational_days WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd2' AND workday = '2026-03-02'),
  7200000000::bigint,
  'T25 mission punches 09:00-11:00 cover only the two completed hours'
);
SELECT is(
  (SELECT off_day FROM public.operational_days WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd2' AND workday = '2026-03-02'),
  0::bigint,
  'T25 mission punches 09:00-11:00 do not count as off-day work'
);
SELECT is(
  (SELECT partial FROM public.operational_days WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd2' AND workday = '2026-03-02'),
  false,
  'T25 a complete mission pair is not partial'
);

SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.save_exception(
      '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_id":"18dddddd-dddd-dddd-dddd-ddddddddddd3","kind":"exempt","workday":"2026-03-02","reason":"exempt"}'::jsonb
    )$$,
  'T25 exemption is saved through the application command'
);
RESET ROLE;
SELECT private.materialize_due_day('18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '18dddddd-dddd-dddd-dddd-ddddddddddd3', '2026-03-02');
SELECT is(
  (SELECT status FROM public.operational_days WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd3' AND workday = '2026-03-02'),
  'exempt',
  'T25 exemption without punches stays exempt'
);
SELECT is(
  (SELECT shortfall FROM public.operational_days WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd3' AND workday = '2026-03-02'),
  0::bigint,
  'T25 exemption without punches has no shortfall'
);
SELECT is(
  (SELECT status FROM public.operational_days WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd1' AND workday = '2026-03-03'),
  'absent',
  'T27 a scheduled day without punches is recovered instead of dropped'
);
SELECT isnt(
  (SELECT status FROM public.operational_days WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd1' AND workday = '2026-03-03'),
  'missing_schedule',
  'T27 a missing punch day with a schedule is not treated as a missing schedule'
);

INSERT INTO public.exceptions (company_id, workday, kind, reason)
VALUES ('18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '2026-03-03', 'holiday', 'company holiday');
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.save_exception(
      '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_id":"18dddddd-dddd-dddd-dddd-ddddddddddd1","kind":"mission","from_on":"2026-03-03","to_on":"2026-03-03","workday":"2026-03-03","reason":"conflict"}'::jsonb
    )$$,
  'P0001',
  'mission_conflict',
  'T25 an employee mission conflicts with a wider company holiday before save'
);
SELECT is(
  (SELECT count(*)::int FROM public.exceptions WHERE employee_id = '18dddddd-dddd-dddd-dddd-ddddddddddd1' AND workday = '2026-03-03' AND kind = 'mission'),
  0,
  'T25 a conflicting mission range is not partially saved'
);

SELECT lives_ok(
  $$SELECT public.save_schedule(
      '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"start_on":"2026-04-01","week_pattern":{"1":{"start":"10:00","end":"18:00"},"2":{"start":"10:00","end":"18:00"},"3":{"start":"10:00","end":"18:00"},"4":{"start":"10:00","end":"18:00"},"5":{"start":"10:00","end":"18:00"}}}'::jsonb
    )$$,
  'T17 a later effective date closes the previous continuous schedule'
);
SELECT is(
  (SELECT upper(active_dates)::text FROM public.schedule_versions WHERE company_id = '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1' AND lower(active_dates) = '2026-01-01'),
  '2026-04-01',
  'T17 the previous schedule ends exclusively on the new effective date'
);
SELECT is(
  (SELECT lower(active_dates)::text FROM public.schedule_versions WHERE company_id = '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1' AND lower(active_dates) = '2026-04-01'),
  '2026-04-01',
  'T17 the new schedule starts on the requested effective date'
);

CREATE TEMP TABLE t32_run AS
SELECT public.refresh_report(
  '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  'summary',
  '{}'::jsonb,
  '18000000-0000-0000-0000-000000000032'
) AS body;
SELECT ok(
  public.export_csv(
    '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    (SELECT (body->>'run_id')::uuid FROM t32_run),
    '{}'::jsonb
  ) LIKE E'\uFEFF%',
  'T32 owner CSV export succeeds under the authenticated role'
);
SELECT throws_ok(
  $$SELECT public.export_csv(
      '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      (SELECT (body->>'run_id')::uuid FROM t32_run),
      '{"branch_id":"18cccccc-cccc-cccc-cccc-ccccccccccc1"}'::jsonb
    )$$,
  'P0001',
  'report_mismatch',
  'T32 export refuses filters that do not match the stored run'
);

RESET ROLE;
SELECT set_config('request.jwt.claims', '{"sub":"18aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '18aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.export_csv(
      '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      (SELECT (body->>'run_id')::uuid FROM t32_run),
      '{}'::jsonb
    )$$,
  '42501',
  'not_authorized',
  'T16 another manager cannot export a foreign company report'
);

RESET ROLE;
SET LOCAL ROLE anon;
SELECT throws_ok(
  $$SELECT public.export_csv(
      '18bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      (SELECT (body->>'run_id')::uuid FROM t32_run),
      '{}'::jsonb
    )$$,
  '42501',
  NULL,
  'T16 an anonymous client cannot export CSV'
);

RESET ROLE;
SELECT is(
  (SELECT prosecdef FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public' AND p.proname = 'export_csv'),
  true,
  'T32 export_csv runs as a narrow definer without opening the private schema'
);
SELECT ok(
  NOT has_schema_privilege('authenticated', 'private', 'USAGE'),
  'T16 authenticated still has no usage on the private schema'
);

SELECT * FROM finish();
ROLLBACK;
