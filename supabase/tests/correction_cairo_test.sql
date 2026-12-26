BEGIN;
SELECT plan(17);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  'c1111111-c111-c111-c111-c11111111111',
  'authenticated', 'authenticated', 'corr-owner@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('c1111111-1111-1111-1111-111111111111', 'c1111111-c111-c111-c111-c11111111111', 'Corr Co');

INSERT INTO public.branches (company_id, id, name, latitude, longitude)
VALUES
  ('c1111111-1111-1111-1111-111111111111', 'c2222222-2222-2222-2222-222222222221', 'HQ', 30.04, 31.23),
  ('c1111111-1111-1111-1111-111111111111', 'c2222222-2222-2222-2222-222222222222', 'Yard', 30.05, 31.24);

INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES ('c1111111-1111-1111-1111-111111111111', 'c3333333-3333-3333-3333-333333333331', '000501', 'Corr Emp');

INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES (
  'c1111111-1111-1111-1111-111111111111',
  'c5555555-5555-5555-5555-555555555551',
  'c3333333-3333-3333-3333-333333333331',
  'c2222222-2222-2222-2222-222222222221',
  daterange('2026-01-01', NULL, '[)'),
  'hire'
);

INSERT INTO public.shift_instances (
  company_id, id, assignment_id, employee_id, branch_id, workday, starts_at, ends_at, day_kind, flags, rule_snapshot
) VALUES (
  'c1111111-1111-1111-1111-111111111111',
  'c7777777-7777-7777-7777-777777777771',
  'c5555555-5555-5555-5555-555555555551',
  'c3333333-3333-3333-3333-333333333331',
  'c2222222-2222-2222-2222-222222222221',
  '2026-03-31',
  private.cairo_ts('2026-03-31', '22:00'),
  private.cairo_ts('2026-04-01', '06:00'),
  'work',
  '{}'::jsonb,
  '{}'::jsonb
);

CREATE TEMP TABLE cairo_fix AS
SELECT
  private.cairo_ts('2026-03-31', '22:00') AS in_at,
  private.cairo_ts('2026-04-01', '06:00') AS out_at,
  private.cairo_ts('2026-04-01', '05:50') AS out_fix,
  private.cairo_ts('2026-04-01', '05:40') AS out_stale,
  private.cairo_ts('2026-04-01', '05:55') AS out_closed,
  private.cairo_ts('2026-12-24', '17:00') AS today_at;
GRANT SELECT ON cairo_fix TO authenticated;

SELECT is(
  private.cairo_date((SELECT in_at FROM cairo_fix)),
  '2026-03-31'::date,
  'overnight start stays on 31 March in Cairo'
);
SELECT is(
  extract(epoch FROM ((SELECT out_at FROM cairo_fix) - (SELECT in_at FROM cairo_fix)))::int,
  28800,
  '22:00-06:00 month-end shift is eight hours away from DST'
);

SELECT set_config('request.jwt.claims', '{"sub":"c1111111-c111-c111-c111-c11111111111","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', 'c1111111-c111-c111-c111-c11111111111', true);
SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.manual_punch(
      'c1111111-1111-1111-1111-111111111111',
      'c3333333-3333-3333-3333-333333333331',
      'IN',
      (SELECT in_at FROM cairo_fix),
      'seed in',
      'c7777777-7777-7777-7777-777777777771'
    )$$,
  'manual IN binds to the selected overnight shift'
);

SELECT lives_ok(
  $$SELECT public.manual_punch(
      'c1111111-1111-1111-1111-111111111111',
      'c3333333-3333-3333-3333-333333333331',
      'OUT',
      (SELECT out_at FROM cairo_fix),
      'seed out',
      'c7777777-7777-7777-7777-777777777771'
    )$$,
  'manual OUT on 1 April stays on the 31 March shift'
);

RESET ROLE;

SELECT is(
  (SELECT workday FROM public.shift_instances WHERE id = 'c7777777-7777-7777-7777-777777777771'),
  '2026-03-31'::date,
  'workday attribution remains the shift start date'
);
SELECT is(
  (SELECT private.cairo_date(occurred_at) FROM public.punches WHERE action = 'OUT' AND shift_id = 'c7777777-7777-7777-7777-777777777771'),
  '2026-04-01'::date,
  'Cairo read-back of the OUT is 1 April'
);
SELECT is(
  (SELECT occurred_at FROM public.punches WHERE action = 'OUT' AND shift_id = 'c7777777-7777-7777-7777-777777777771'),
  (SELECT out_at FROM cairo_fix),
  'UTC persistence matches Cairo 06:00'
);
SELECT is(
  (SELECT recorded FROM public.operational_days WHERE shift_id = 'c7777777-7777-7777-7777-777777777771'),
  28800000000::bigint,
  'operational recorded duration is eight hours'
);
SELECT is(
  (SELECT workday FROM public.operational_days WHERE shift_id = 'c7777777-7777-7777-7777-777777777771'),
  '2026-03-31'::date,
  'operational day belongs to March'
);

CREATE TEMP TABLE overnight_out AS
SELECT id, version FROM public.punches
WHERE shift_id = 'c7777777-7777-7777-7777-777777777771' AND action = 'OUT';
GRANT SELECT ON overnight_out TO authenticated;

SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.amend_punch(
      'c1111111-1111-1111-1111-111111111111',
      (SELECT id FROM overnight_out),
      1,
      'OUT',
      (SELECT out_fix FROM cairo_fix),
      false,
      'first correction'
    )$$,
  'first correction of version 1 succeeds'
);

SELECT throws_ok(
  $$SELECT public.amend_punch(
      'c1111111-1111-1111-1111-111111111111',
      (SELECT id FROM overnight_out),
      1,
      'OUT',
      (SELECT out_stale FROM cairo_fix),
      false,
      'stale version'
    )$$,
  'P0001',
  'version_conflict',
  'second correction of the old version is rejected'
);

RESET ROLE;

SELECT is(
  (SELECT occurred_at FROM public.punches WHERE id = (SELECT id FROM overnight_out)),
  (SELECT out_at FROM cairo_fix),
  'original punch timestamp is preserved'
);
SELECT is(
  (SELECT reason FROM public.punch_revisions WHERE punch_id = (SELECT id FROM overnight_out) AND revision = 1),
  'first correction',
  'audit revision keeps the reason'
);
SELECT is(
  (SELECT actor_id FROM public.punch_revisions WHERE punch_id = (SELECT id FROM overnight_out) AND revision = 1),
  'c1111111-c111-c111-c111-c11111111111'::uuid,
  'audit revision keeps the actor'
);

INSERT INTO public.branch_periods (company_id, branch_id, month_start, state, source_version)
VALUES ('c1111111-1111-1111-1111-111111111111', 'c2222222-2222-2222-2222-222222222221', '2026-03-01', 'closed', 1)
ON CONFLICT (company_id, branch_id, month_start) DO UPDATE SET state = 'closed';

SET LOCAL ROLE authenticated;

SELECT throws_ok(
  $$SELECT public.amend_punch(
      'c1111111-1111-1111-1111-111111111111',
      (SELECT id FROM overnight_out),
      2,
      'OUT',
      (SELECT out_closed FROM cairo_fix),
      false,
      'closed march'
    )$$,
  'P0001',
  'period_closed',
  'closed March blocks an overnight correction attributed to March'
);

SELECT throws_ok(
  $$SELECT public.manual_punch(
      'c1111111-1111-1111-1111-111111111111',
      'c3333333-3333-3333-3333-333333333331',
      'OUT',
      (SELECT today_at FROM cairo_fix),
      'today leak',
      'c7777777-7777-7777-7777-777777777771'
    )$$,
  'P0001',
  'correction_date_mismatch',
  'today is rejected when it is not a shift candidate date'
);

RESET ROLE;

SELECT is(
  (SELECT count(*)::int FROM public.report_runs WHERE company_id = 'c1111111-1111-1111-1111-111111111111'),
  0,
  'corrections do not auto-generate reports'
);

SELECT * FROM finish();
ROLLBACK;
