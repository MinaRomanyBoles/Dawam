BEGIN;
SELECT plan(32);

-- Independent expected microseconds for 09:00-17:00 examples.
-- 7:15=26100000000, 6:45=24300000000, 0:30=1800000000, 1:15=4500000000,
-- 8:00=28800000000, 8:10=29400000000, 7:40=27600000000, 0:20=1200000000,
-- 3:00=10800000000, 2:00=7200000000, 6:00=21600000000, 1:00=3600000000.

CREATE TEMP TABLE shift_win AS
SELECT
  private.cairo_ts('2026-03-02', '09:00') AS starts_at,
  private.cairo_ts('2026-03-02', '17:00') AS ends_at;

SELECT is(
  (SELECT (private.compute_metrics(
      (SELECT starts_at FROM shift_win), (SELECT ends_at FROM shift_win),
      ARRAY[
        tstzrange(private.cairo_ts('2026-03-02', '09:15'), private.cairo_ts('2026-03-02', '12:00'), '[)'),
        tstzrange(private.cairo_ts('2026-03-02', '13:00'), private.cairo_ts('2026-03-02', '17:30'), '[)')
      ], 'work', true, NULL
    )->>'recorded')::bigint),
  26100000000::bigint,
  'ex1 recorded matches independent 7:15'
);
SELECT is(
  (SELECT (private.compute_metrics(
      (SELECT starts_at FROM shift_win), (SELECT ends_at FROM shift_win),
      ARRAY[
        tstzrange(private.cairo_ts('2026-03-02', '09:00'), private.cairo_ts('2026-03-02', '13:00'), '[)'),
        tstzrange(private.cairo_ts('2026-03-02', '12:00'), private.cairo_ts('2026-03-02', '17:00'), '[)')
      ], 'work', true, NULL
    )->>'recorded')::bigint),
  28800000000::bigint,
  'ex2 overlap recorded matches independent 8:00'
);
SELECT is(
  (SELECT (private.compute_metrics(
      (SELECT starts_at FROM shift_win), (SELECT ends_at FROM shift_win),
      ARRAY[
        tstzrange(private.cairo_ts('2026-03-02', '09:00'), private.cairo_ts('2026-03-02', '16:00'), '[)'),
        tstzrange(private.cairo_ts('2026-03-02', '18:00'), private.cairo_ts('2026-03-02', '19:00'), '[)')
      ], 'work', true, NULL
    )->>'early')::bigint),
  3600000000::bigint,
  'ex3 early leave matches independent 1:00'
);
SELECT is(
  (SELECT (private.compute_metrics(
      (SELECT starts_at FROM shift_win), (SELECT ends_at FROM shift_win),
      ARRAY[
        tstzrange(private.cairo_ts('2026-03-02', '08:00'), private.cairo_ts('2026-03-02', '08:30'), '[)'),
        tstzrange(private.cairo_ts('2026-03-02', '09:20'), private.cairo_ts('2026-03-02', '17:00'), '[)')
      ], 'work', true, NULL
    )->>'shortfall')::bigint),
  1200000000::bigint,
  'ex4 shortfall matches independent 0:20'
);
SELECT is(
  (SELECT private.compute_metrics(
      (SELECT starts_at FROM shift_win), (SELECT ends_at FROM shift_win),
      ARRAY[tstzrange(private.cairo_ts('2026-03-02', '18:00'), private.cairo_ts('2026-03-02', '21:00'), '[)')],
      'work', true, NULL
    )->>'status'),
  'absent',
  'ex5 status is absent'
);
SELECT is(
  (SELECT (private.compute_metrics(
      (SELECT starts_at FROM shift_win), (SELECT ends_at FROM shift_win),
      ARRAY[tstzrange(private.cairo_ts('2026-03-02', '09:00'), private.cairo_ts('2026-03-02', '11:00'), '[)')],
      'mission', true, NULL
    )->>'recorded')::bigint),
  7200000000::bigint,
  'ex6 mission recorded matches independent 2:00'
);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES
(
  '00000000-0000-0000-0000-000000000000',
  '12111111-c111-c111-c111-c11111111111',
  'authenticated', 'authenticated', 'acc-t12-owner@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  '16111111-c111-c111-c111-c11111111111',
  'authenticated', 'authenticated', 'acc-t16-other@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name) VALUES
('12111111-1111-1111-1111-111111111111', '12111111-c111-c111-c111-c11111111111', 'ACC T12 Co'),
('16111111-1111-1111-1111-111111111111', '16111111-c111-c111-c111-c11111111111', 'ACC T16 Other');

INSERT INTO public.branches (company_id, id, name, latitude, longitude, location_required)
VALUES ('12111111-1111-1111-1111-111111111111', '12111111-2222-2222-2222-222222222221', 'HQ', 30.0444, 31.2357, true);

INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES ('12111111-1111-1111-1111-111111111111', '12111111-3333-3333-3333-333333333331', '910121', 'T12 Emp');

INSERT INTO public.employee_secrets (company_id, employee_id, pin_hash, credential_version)
VALUES ('12111111-1111-1111-1111-111111111111', '12111111-3333-3333-3333-333333333331', extensions.crypt('123456', extensions.gen_salt('bf')), 1);

INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES (
  '12111111-1111-1111-1111-111111111111',
  '12111111-5555-5555-5555-555555555551',
  '12111111-3333-3333-3333-333333333331',
  '12111111-2222-2222-2222-222222222221',
  daterange('2026-01-01', NULL, '[)'),
  'hire'
);

INSERT INTO public.schedule_versions (company_id, active_dates, week_pattern, timezone)
VALUES (
  '12111111-1111-1111-1111-111111111111',
  daterange('2026-01-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
);

INSERT INTO public.sessions (company_id, id, branch_id, validity, state)
VALUES (
  '12111111-1111-1111-1111-111111111111',
  '12111111-6666-6666-6666-666666666661',
  '12111111-2222-2222-2222-222222222221',
  tstzrange(now() - interval '1 hour', now() + interval '8 hours', '[)'),
  'active'
);

INSERT INTO public.policy_versions (
  company_id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng
) VALUES (
  '12111111-1111-1111-1111-111111111111',
  '12111111-2222-2222-2222-222222222221',
  '12111111-6666-6666-6666-666666666661',
  1, false, true, 30.0444, 31.2357
);

CREATE TEMP TABLE t12_in AS
SELECT public.employee_prepare_punch('12111111-0000-0000-0000-000000000001', '910121', '123456', 'IN') AS prep;

SELECT ok(
  (public.employee_record_punch(
    '12111111-0000-0000-0000-000000000001',
    (SELECT prep->>'challenge' FROM t12_in),
    NULL, 30.0444, 31.2357, 8, now()
  )->>'accepted')::boolean,
  'seed IN accepted'
);

UPDATE public.punches
SET occurred_at = now() - interval '4 minutes 59 seconds'
WHERE employee_id = '12111111-3333-3333-3333-333333333331';

SELECT is(
  public.employee_prepare_punch('12111111-0000-0000-0000-000000000002', '910121', '123456', 'OUT')->>'error',
  'cooldown',
  'reverse movement at 04:59 is rejected'
);

UPDATE public.punches
SET occurred_at = now() - interval '5 minutes'
WHERE employee_id = '12111111-3333-3333-3333-333333333331';

CREATE TEMP TABLE t12_out AS
SELECT public.employee_prepare_punch('12111111-0000-0000-0000-000000000003', '910121', '123456', 'OUT') AS prep;

SELECT ok(
  (SELECT (prep->>'ok')::boolean FROM t12_out),
  'reverse movement at 05:00 is eligible'
);

SELECT ok(
  (public.employee_record_punch(
    '12111111-0000-0000-0000-000000000003',
    (SELECT prep->>'challenge' FROM t12_out),
    NULL, 30.0444, 31.2357, 8, now()
  )->>'accepted')::boolean,
  'eligible reverse OUT is accepted once'
);

UPDATE public.punches
SET occurred_at = now() - interval '6 minutes'
WHERE employee_id = '12111111-3333-3333-3333-333333333331';

SELECT ok(
  (public.employee_prepare_punch('12111111-0000-0000-0000-000000000004', '910121', '123456', 'IN')->>'ok')::boolean,
  'success cooldown expiry is independent of later verification failure'
);

CREATE TEMP TABLE fail_prep AS
SELECT public.employee_prepare_punch('12111111-0000-0000-0000-000000000099', '910121', '000000', 'IN') AS prep;

SELECT is(
  (SELECT prep->>'error' FROM fail_prep),
  'verification_failed',
  'failed verification stays a generic failure'
);

SELECT set_config('request.jwt.claims', '{"sub":"16111111-c111-c111-c111-c11111111111","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '16111111-c111-c111-c111-c11111111111', true);
SET LOCAL ROLE authenticated;

SELECT is(
  (SELECT count(*)::int FROM public.punches WHERE company_id = '12111111-1111-1111-1111-111111111111'),
  0,
  'other manager cannot read punches of another company'
);
SELECT is(
  (SELECT count(*)::int FROM public.report_runs WHERE company_id = '12111111-1111-1111-1111-111111111111'),
  0,
  'other manager cannot read reports of another company'
);
SELECT throws_ok(
  $$SELECT public.refresh_report('12111111-1111-1111-1111-111111111111', 'days', '{}'::jsonb, '12111111-9999-9999-9999-999999999991')$$,
  '42501',
  NULL,
  'other manager cannot refresh another company report'
);
SELECT throws_ok(
  $$SELECT public.amend_punch('12111111-1111-1111-1111-111111111111', gen_random_uuid(), 1, 'OUT', now(), false, 'x')$$,
  '42501',
  NULL,
  'other manager cannot amend another company punch'
);
RESET ROLE;
SET LOCAL ROLE anon;
SELECT throws_ok(
  $$SELECT count(*) FROM public.punch_attempts$$,
  '42501',
  NULL,
  'anon cannot read punch attempts'
);
SELECT throws_ok(
  $$SELECT count(*) FROM public.location_evidence$$,
  '42501',
  NULL,
  'anon cannot read location evidence'
);
RESET ROLE;

SELECT set_config('request.jwt.claims', '{"sub":"12111111-c111-c111-c111-c11111111111","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '12111111-c111-c111-c111-c11111111111', true);
SET LOCAL ROLE authenticated;

SELECT is(
  (public.read_last_report('12111111-1111-1111-1111-111111111111', 'days', '{}'::jsonb)->>'found')::boolean,
  false,
  'opening a report before refresh does not compute a result'
);

SELECT ok(
  (public.refresh_report('12111111-1111-1111-1111-111111111111', 'days', '{}'::jsonb, '12111111-9999-9999-9999-999999999992')->>'ok')::boolean,
  'explicit refresh creates the first report'
);

CREATE TEMP TABLE first_report AS
SELECT public.read_last_report('12111111-1111-1111-1111-111111111111', 'days', '{}'::jsonb) AS payload;
GRANT SELECT ON first_report TO authenticated;

SELECT ok(
  ((SELECT payload FROM first_report)->>'found')::boolean,
  'last successful report is readable after refresh'
);

RESET ROLE;
UPDATE public.branch_periods
SET source_version = source_version + 1
WHERE company_id = '12111111-1111-1111-1111-111111111111';
SET LOCAL ROLE authenticated;

SELECT is(
  (public.read_last_report('12111111-1111-1111-1111-111111111111', 'days', '{}'::jsonb)->>'stale')::boolean,
  true,
  'changed source marks the last report stale'
);
SELECT is(
  (public.read_last_report('12111111-1111-1111-1111-111111111111', 'days', '{}'::jsonb)->>'calculated_at'),
  ((SELECT payload FROM first_report)->>'calculated_at'),
  'stale read keeps the previous calculation timestamp'
);

SELECT is(
  (public.refresh_report(
      '12111111-1111-1111-1111-111111111111',
      'days',
      '{"branch_id":"not-a-uuid"}'::jsonb,
      '12111111-9999-9999-9999-999999999993'
    )->>'kept_previous')::boolean,
  true,
  'failed refresh keeps the previous successful report'
);
SELECT is(
  (public.read_last_report('12111111-1111-1111-1111-111111111111', 'days', '{}'::jsonb)->>'run_id'),
  ((SELECT payload FROM first_report)->>'run_id'),
  'failed refresh does not replace the last successful run'
);

RESET ROLE;

INSERT INTO public.shift_instances (
  company_id, id, assignment_id, employee_id, branch_id, workday, starts_at, ends_at, day_kind
) VALUES (
  '12111111-1111-1111-1111-111111111111',
  '12111111-7777-7777-7777-777777777771',
  '12111111-5555-5555-5555-555555555551',
  '12111111-3333-3333-3333-333333333331',
  '12111111-2222-2222-2222-222222222221',
  '2026-03-03',
  private.cairo_ts('2026-03-03', '09:00'),
  private.cairo_ts('2026-03-03', '17:00'),
  'work'
);

INSERT INTO public.punches (
  company_id, id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
) VALUES (
  '12111111-1111-1111-1111-111111111111',
  '12111111-8888-8888-8888-888888888881',
  '12111111-3333-3333-3333-333333333331',
  '12111111-2222-2222-2222-222222222221',
  '12111111-5555-5555-5555-555555555551',
  '12111111-7777-7777-7777-777777777771',
  'IN', private.cairo_ts('2026-03-03', '09:05'), 'manual',
  '12111111-c111-c111-c111-c11111111111', 'open historical in'
);
SELECT private.rebuild_shift('12111111-1111-1111-1111-111111111111', '12111111-7777-7777-7777-777777777771');

SELECT lives_ok($$SELECT private.recover_due_work('12111111-1111-1111-1111-111111111111')$$, 'recovery runs after a missed job window');
SELECT is(
  (SELECT count(*)::int FROM public.alerts WHERE source_key = 'shift_end:12111111-7777-7777-7777-777777777771' AND resolved_at IS NULL),
  1,
  'recovery raises one missing-out alert'
);
SELECT lives_ok($$SELECT private.recover_due_work('12111111-1111-1111-1111-111111111111')$$, 'recovery stays idempotent');
SELECT is(
  (SELECT count(*)::int FROM public.alerts WHERE source_key = 'shift_end:12111111-7777-7777-7777-777777777771' AND resolved_at IS NULL),
  1,
  'recovery does not duplicate the alert'
);

SET LOCAL ROLE authenticated;
SELECT is(
  (public.read_dashboard('12111111-1111-1111-1111-111111111111')->>'open_alerts')::int >= 1,
  true,
  'dashboard counter includes the recovered alert'
);
RESET ROLE;

INSERT INTO public.punches (
  company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
)
SELECT
  s.company_id, s.employee_id, s.branch_id, s.assignment_id, s.id, 'OUT', private.cairo_ts('2026-03-03', '17:00'),
  'manual', '12111111-c111-c111-c111-c11111111111', 'resolve missing out'
FROM public.shift_instances s
WHERE s.id = '12111111-7777-7777-7777-777777777771';
SELECT private.rebuild_shift('12111111-1111-1111-1111-111111111111', '12111111-7777-7777-7777-777777777771');
SELECT private.resolve_alert('12111111-1111-1111-1111-111111111111', 'shift_end:12111111-7777-7777-7777-777777777771');

SET LOCAL ROLE authenticated;
SELECT is(
  (public.read_dashboard('12111111-1111-1111-1111-111111111111')->>'open_alerts')::int,
  0,
  'dashboard counter drops after the missing exit is resolved'
);
RESET ROLE;

SELECT is(
  (SELECT count(*)::int FROM public.report_runs WHERE company_id = '12111111-1111-1111-1111-111111111111' AND request_id = '12111111-9999-9999-9999-999999999992'),
  1,
  'recovery does not refresh reports automatically'
);

SELECT * FROM finish();
ROLLBACK;
