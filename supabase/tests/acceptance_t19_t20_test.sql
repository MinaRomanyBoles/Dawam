BEGIN;
SELECT plan(21);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  '19111111-c111-c111-c111-c11111111111',
  'authenticated', 'authenticated', 'acc-t19-owner@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('19111111-1111-1111-1111-111111111111', '19111111-c111-c111-c111-c11111111111', 'ACC T19 Co');

INSERT INTO public.branches (company_id, id, name, latitude, longitude)
VALUES
  ('19111111-1111-1111-1111-111111111111', '19111111-2222-2222-2222-222222222221', 'Hist', 30.04, 31.23),
  ('19111111-1111-1111-1111-111111111111', '19111111-2222-2222-2222-222222222222', 'Live', 30.05, 31.24),
  ('19111111-1111-1111-1111-111111111111', '19111111-2222-2222-2222-222222222223', 'Dst', 30.06, 31.25);

INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES
  ('19111111-1111-1111-1111-111111111111', '19111111-3333-3333-3333-333333333331', '910191', 'Hist Emp'),
  ('19111111-1111-1111-1111-111111111111', '19111111-3333-3333-3333-333333333332', '910192', 'Live Emp'),
  ('19111111-1111-1111-1111-111111111111', '19111111-3333-3333-3333-333333333333', '910193', 'Dst Emp');

INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES
  ('19111111-1111-1111-1111-111111111111', '19111111-5555-5555-5555-555555555551', '19111111-3333-3333-3333-333333333331', '19111111-2222-2222-2222-222222222221', daterange('2026-01-01', NULL, '[)'), 'hire'),
  ('19111111-1111-1111-1111-111111111111', '19111111-5555-5555-5555-555555555552', '19111111-3333-3333-3333-333333333332', '19111111-2222-2222-2222-222222222222', daterange('2026-01-01', NULL, '[)'), 'hire'),
  ('19111111-1111-1111-1111-111111111111', '19111111-5555-5555-5555-555555555553', '19111111-3333-3333-3333-333333333333', '19111111-2222-2222-2222-222222222223', daterange('2026-01-01', NULL, '[)'), 'hire');

INSERT INTO public.shift_instances (
  company_id, id, assignment_id, employee_id, branch_id, workday, starts_at, ends_at, day_kind, flags, rule_snapshot
) VALUES
(
  '19111111-1111-1111-1111-111111111111',
  '19111111-7777-7777-7777-777777777771',
  '19111111-5555-5555-5555-555555555551',
  '19111111-3333-3333-3333-333333333331',
  '19111111-2222-2222-2222-222222222221',
  '2026-03-31',
  private.cairo_ts('2026-03-31', '22:00'),
  private.cairo_ts('2026-04-01', '06:00'),
  'work', '{}'::jsonb, '{}'::jsonb
),
(
  '19111111-1111-1111-1111-111111111111',
  '19111111-7777-7777-7777-777777777772',
  '19111111-5555-5555-5555-555555555552',
  '19111111-3333-3333-3333-333333333332',
  '19111111-2222-2222-2222-222222222222',
  private.cairo_date(now()),
  now() - interval '2 hours',
  now() + interval '6 hours',
  'work', '{}'::jsonb, '{}'::jsonb
),
(
  '19111111-1111-1111-1111-111111111111',
  '19111111-7777-7777-7777-777777777773',
  '19111111-5555-5555-5555-555555555553',
  '19111111-3333-3333-3333-333333333333',
  '19111111-2222-2222-2222-222222222223',
  '2026-10-29',
  private.cairo_ts('2026-10-29', '09:00'),
  private.cairo_ts('2026-10-29', '23:50'),
  'work', '{}'::jsonb, '{}'::jsonb
);

CREATE TEMP TABLE t19_clock AS
SELECT
  private.cairo_ts('2026-03-31', '22:00') AS in_at,
  private.cairo_ts('2026-04-01', '06:00') AS out_at,
  private.cairo_ts('2026-10-29', '09:00') AS dst_in,
  timestamptz '2026-10-29 20:30:00+00' AS dst_utc,
  timestamptz '2026-10-29 21:30:00+00' AS std_utc,
  date_trunc('month', private.cairo_date(now()))::date AS live_month;
GRANT SELECT ON t19_clock TO authenticated;

SELECT is(
  extract(epoch FROM ((SELECT out_at FROM t19_clock) - (SELECT in_at FROM t19_clock)))::int,
  28800,
  'historical 22:00-06:00 month-end shift is eight hours away from DST'
);

SELECT set_config('request.jwt.claims', '{"sub":"19111111-c111-c111-c111-c11111111111","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '19111111-c111-c111-c111-c11111111111', true);
SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.manual_punch(
      '19111111-1111-1111-1111-111111111111',
      '19111111-3333-3333-3333-333333333331',
      'IN',
      (SELECT in_at FROM t19_clock),
      'seed overnight in',
      '19111111-7777-7777-7777-777777777771'
    )$$,
  'historical overnight IN binds to 31 March shift'
);

SELECT lives_ok(
  $$SELECT public.manual_punch(
      '19111111-1111-1111-1111-111111111111',
      '19111111-3333-3333-3333-333333333331',
      'OUT',
      (SELECT out_at FROM t19_clock),
      'missing exit next day',
      '19111111-7777-7777-7777-777777777771'
    )$$,
  'missing exit 06:00 on 1 April is accepted for the overnight shift'
);

RESET ROLE;

SELECT is(
  (SELECT occurred_at FROM public.punches WHERE shift_id = '19111111-7777-7777-7777-777777777771' AND action = 'OUT'),
  (SELECT out_at FROM t19_clock),
  'persisted OUT instant matches Cairo 06:00 on 1 April'
);
SELECT is(
  private.cairo_date((SELECT occurred_at FROM public.punches WHERE shift_id = '19111111-7777-7777-7777-777777777771' AND action = 'OUT')),
  '2026-04-01'::date,
  'Cairo read-back date of the corrected exit is 1 April'
);
SELECT is(
  (SELECT private.cairo_wall(occurred_at)::time FROM public.punches WHERE shift_id = '19111111-7777-7777-7777-777777777771' AND action = 'OUT'),
  '06:00:00'::time,
  'Cairo read-back clock of the corrected exit is 06:00'
);
SELECT is(
  (SELECT recorded FROM public.operational_days WHERE shift_id = '19111111-7777-7777-7777-777777777771'),
  28800000000::bigint,
  'eight hours credited to the overnight shift'
);
SELECT is(
  (SELECT workday FROM public.operational_days WHERE shift_id = '19111111-7777-7777-7777-777777777771'),
  '2026-03-31'::date,
  'overnight hours stay on the starting March workday'
);

INSERT INTO public.punches (
  company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
) VALUES (
  '19111111-1111-1111-1111-111111111111',
  '19111111-3333-3333-3333-333333333332',
  '19111111-2222-2222-2222-222222222222',
  '19111111-5555-5555-5555-555555555552',
  '19111111-7777-7777-7777-777777777772',
  'IN', now() - interval '90 minutes', 'manual',
  '19111111-c111-c111-c111-c11111111111', 'active in'
);
SELECT private.rebuild_shift('19111111-1111-1111-1111-111111111111', '19111111-7777-7777-7777-777777777772');

INSERT INTO public.branch_periods (company_id, branch_id, month_start, state, source_version)
VALUES (
  '19111111-1111-1111-1111-111111111111',
  '19111111-2222-2222-2222-222222222222',
      (SELECT live_month FROM t19_clock),
      'open', 1
);

SET LOCAL ROLE authenticated;
SELECT ok(
  (public.check_close(
      '19111111-1111-1111-1111-111111111111',
      '19111111-2222-2222-2222-222222222222',
      (SELECT live_month FROM t19_clock)
    )->>'ok')::boolean IS NOT TRUE,
  'active shift blocks month close before ends_at'
);
SELECT ok(
  EXISTS (
    SELECT 1
    FROM jsonb_array_elements(
      public.check_close(
        '19111111-1111-1111-1111-111111111111',
        '19111111-2222-2222-2222-222222222222',
        (SELECT live_month FROM t19_clock)
      )->'blockers'
    ) AS b
    WHERE b->>'reason' = 'shift_not_ended'
  ),
  'active shift close blocker is shift_not_ended'
);
RESET ROLE;

SELECT is(
  (SELECT dst_utc FROM t19_clock),
  timestamptz '2026-10-29 20:30:00+00',
  'independent expected DST instant for 23:30 is 20:30 UTC'
);
SELECT is(
  (SELECT std_utc FROM t19_clock),
  timestamptz '2026-10-29 21:30:00+00',
  'independent expected standard instant for 23:30 is 21:30 UTC'
);
SELECT isnt(
  (SELECT dst_utc FROM t19_clock),
  (SELECT std_utc FROM t19_clock),
  'the two Cairo offsets produce distinct UTC instants'
);
SELECT is(
  extract(epoch FROM ((SELECT std_utc FROM t19_clock) - (SELECT dst_utc FROM t19_clock)))::int,
  3600,
  'elapsed duration between the two offsets is one hour'
);

SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.manual_punch(
      '19111111-1111-1111-1111-111111111111',
      '19111111-3333-3333-3333-333333333333',
      'IN',
      (SELECT dst_in FROM t19_clock),
      'dst in',
      '19111111-7777-7777-7777-777777777773'
    )$$,
  'DST workday IN is accepted'
);
SELECT lives_ok(
  $$SELECT public.manual_punch(
      '19111111-1111-1111-1111-111111111111',
      '19111111-3333-3333-3333-333333333333',
      'OUT',
      (SELECT dst_utc FROM t19_clock),
      'dst out',
      '19111111-7777-7777-7777-777777777773'
    )$$,
  'DST offset OUT is accepted'
);
RESET ROLE;

CREATE TEMP TABLE dst_out AS
SELECT id, version FROM public.punches
WHERE shift_id = '19111111-7777-7777-7777-777777777773' AND action = 'OUT';
GRANT SELECT ON dst_out TO authenticated;

SELECT is(
  (SELECT occurred_at FROM public.punches WHERE id = (SELECT id FROM dst_out)),
  (SELECT dst_utc FROM t19_clock),
  'DST selection persists 20:30 UTC'
);

SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.amend_punch(
      '19111111-1111-1111-1111-111111111111',
      (SELECT id FROM dst_out),
      1,
      'OUT',
      (SELECT std_utc FROM t19_clock),
      false,
      'choose standard offset'
    )$$,
  'standard offset correction of the repeated hour succeeds'
);
RESET ROLE;

SELECT is(
  (SELECT occurred_at FROM public.punches WHERE id = (SELECT id FROM dst_out)),
  (SELECT dst_utc FROM t19_clock),
  'original DST punch timestamp is preserved after offset correction'
);
SELECT is(
  (SELECT occurred_at FROM public.punch_revisions WHERE punch_id = (SELECT id FROM dst_out) AND revision = 1),
  (SELECT std_utc FROM t19_clock),
  'standard offset revision persists 21:30 UTC'
);
SELECT is(
  private.cairo_wall((SELECT std_utc FROM t19_clock))::time,
  '23:30:00'::time,
  'standard offset still reads back as Cairo 23:30'
);

SELECT * FROM finish();
ROLLBACK;
