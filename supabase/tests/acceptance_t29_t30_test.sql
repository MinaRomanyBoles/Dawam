BEGIN;
SELECT plan(19);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  '29111111-c111-c111-c111-c11111111111',
  'authenticated', 'authenticated', 'acc-t29-owner@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('29111111-1111-1111-1111-111111111111', '29111111-c111-c111-c111-c11111111111', 'ACC T29 Co');

INSERT INTO public.branches (company_id, id, name, latitude, longitude)
VALUES
  ('29111111-1111-1111-1111-111111111111', '29111111-2222-2222-2222-222222222221', 'Eligible', 30.04, 31.23),
  ('29111111-1111-1111-1111-111111111111', '29111111-2222-2222-2222-222222222222', 'MissingOut', 30.05, 31.24),
  ('29111111-1111-1111-1111-111111111111', '29111111-2222-2222-2222-222222222223', 'LateManual', 30.06, 31.25);

INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES
  ('29111111-1111-1111-1111-111111111111', '29111111-3333-3333-3333-333333333331', '910291', 'Eligible Emp'),
  ('29111111-1111-1111-1111-111111111111', '29111111-3333-3333-3333-333333333332', '910292', 'Missing Emp'),
  ('29111111-1111-1111-1111-111111111111', '29111111-3333-3333-3333-333333333333', '910293', 'Late Emp');

INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES
  ('29111111-1111-1111-1111-111111111111', '29111111-5555-5555-5555-555555555551', '29111111-3333-3333-3333-333333333331', '29111111-2222-2222-2222-222222222221', daterange('2026-03-02', '2026-03-03', '[)'), 'hire'),
  ('29111111-1111-1111-1111-111111111111', '29111111-5555-5555-5555-555555555552', '29111111-3333-3333-3333-333333333332', '29111111-2222-2222-2222-222222222222', daterange('2026-03-31', '2026-04-01', '[)'), 'hire'),
  ('29111111-1111-1111-1111-111111111111', '29111111-5555-5555-5555-555555555553', '29111111-3333-3333-3333-333333333333', '29111111-2222-2222-2222-222222222223', daterange('2026-03-02', '2026-03-03', '[)'), 'hire');

INSERT INTO public.schedule_versions (company_id, branch_id, active_dates, week_pattern, timezone) VALUES
(
  '29111111-1111-1111-1111-111111111111',
  '29111111-2222-2222-2222-222222222221',
  daterange('2026-03-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
),
(
  '29111111-1111-1111-1111-111111111111',
  '29111111-2222-2222-2222-222222222222',
  daterange('2026-03-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"22:00","end":"06:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
),
(
  '29111111-1111-1111-1111-111111111111',
  '29111111-2222-2222-2222-222222222223',
  daterange('2026-03-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
);

INSERT INTO public.shift_instances (
  company_id, id, assignment_id, employee_id, branch_id, workday, starts_at, ends_at, day_kind, flags, rule_snapshot
) VALUES
(
  '29111111-1111-1111-1111-111111111111', '29111111-7777-7777-7777-777777777771',
  '29111111-5555-5555-5555-555555555551', '29111111-3333-3333-3333-333333333331',
  '29111111-2222-2222-2222-222222222221', '2026-03-02',
  private.cairo_ts('2026-03-02', '09:00'), private.cairo_ts('2026-03-02', '17:00'),
  'work', '{}'::jsonb, '{}'::jsonb
),
(
  '29111111-1111-1111-1111-111111111111', '29111111-7777-7777-7777-777777777772',
  '29111111-5555-5555-5555-555555555552', '29111111-3333-3333-3333-333333333332',
  '29111111-2222-2222-2222-222222222222', '2026-03-31',
  private.cairo_ts('2026-03-31', '22:00'), private.cairo_ts('2026-04-01', '06:00'),
  'work', '{}'::jsonb, '{}'::jsonb
),
(
  '29111111-1111-1111-1111-111111111111', '29111111-7777-7777-7777-777777777773',
  '29111111-5555-5555-5555-555555555553', '29111111-3333-3333-3333-333333333333',
  '29111111-2222-2222-2222-222222222223', '2026-03-02',
  private.cairo_ts('2026-03-02', '09:00'), private.cairo_ts('2026-03-02', '17:00'),
  'work', '{}'::jsonb, '{}'::jsonb
);

INSERT INTO public.punches (
  company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
) VALUES
(
  '29111111-1111-1111-1111-111111111111', '29111111-3333-3333-3333-333333333331',
  '29111111-2222-2222-2222-222222222221', '29111111-5555-5555-5555-555555555551',
  '29111111-7777-7777-7777-777777777771', 'IN', private.cairo_ts('2026-03-02', '09:00'),
  'manual', '29111111-c111-c111-c111-c11111111111', 'eligible in'
),
(
  '29111111-1111-1111-1111-111111111111', '29111111-3333-3333-3333-333333333331',
  '29111111-2222-2222-2222-222222222221', '29111111-5555-5555-5555-555555555551',
  '29111111-7777-7777-7777-777777777771', 'OUT', private.cairo_ts('2026-03-02', '17:00'),
  'manual', '29111111-c111-c111-c111-c11111111111', 'eligible out'
),
(
  '29111111-1111-1111-1111-111111111111', '29111111-3333-3333-3333-333333333332',
  '29111111-2222-2222-2222-222222222222', '29111111-5555-5555-5555-555555555552',
  '29111111-7777-7777-7777-777777777772', 'IN', private.cairo_ts('2026-03-31', '22:05'),
  'manual', '29111111-c111-c111-c111-c11111111111', 'missing out'
),
(
  '29111111-1111-1111-1111-111111111111', '29111111-3333-3333-3333-333333333333',
  '29111111-2222-2222-2222-222222222223', '29111111-5555-5555-5555-555555555553',
  '29111111-7777-7777-7777-777777777773', 'IN', private.cairo_ts('2026-03-02', '08:00'),
  'manual', '29111111-c111-c111-c111-c11111111111', 'early in'
),
(
  '29111111-1111-1111-1111-111111111111', '29111111-3333-3333-3333-333333333333',
  '29111111-2222-2222-2222-222222222223', '29111111-5555-5555-5555-555555555553',
  '29111111-7777-7777-7777-777777777773', 'OUT', private.cairo_ts('2026-03-02', '08:30'),
  'manual', '29111111-c111-c111-c111-c11111111111', 'early out'
),
(
  '29111111-1111-1111-1111-111111111111', '29111111-3333-3333-3333-333333333333',
  '29111111-2222-2222-2222-222222222223', '29111111-5555-5555-5555-555555555553',
  '29111111-7777-7777-7777-777777777773', 'IN', private.cairo_ts('2026-03-02', '09:20'),
  'manual', '29111111-c111-c111-c111-c11111111111', 'late return'
),
(
  '29111111-1111-1111-1111-111111111111', '29111111-3333-3333-3333-333333333333',
  '29111111-2222-2222-2222-222222222223', '29111111-5555-5555-5555-555555555553',
  '29111111-7777-7777-7777-777777777773', 'OUT', private.cairo_ts('2026-03-02', '17:00'),
  'manual', '29111111-c111-c111-c111-c11111111111', 'late out'
);

SELECT private.rebuild_shift('29111111-1111-1111-1111-111111111111', '29111111-7777-7777-7777-777777777771');
SELECT private.rebuild_shift('29111111-1111-1111-1111-111111111111', '29111111-7777-7777-7777-777777777772');
SELECT private.rebuild_shift('29111111-1111-1111-1111-111111111111', '29111111-7777-7777-7777-777777777773');

CREATE TEMP TABLE t29_clock AS
SELECT
  private.cairo_ts('2026-04-01', '06:00') AS missing_out_at,
  private.cairo_ts('2026-03-02', '16:50') AS closed_fix;
GRANT SELECT ON t29_clock TO authenticated;

INSERT INTO public.branch_periods (company_id, branch_id, month_start, state, source_version)
VALUES
  ('29111111-1111-1111-1111-111111111111', '29111111-2222-2222-2222-222222222221', '2026-03-01', 'open', 1),
  ('29111111-1111-1111-1111-111111111111', '29111111-2222-2222-2222-222222222222', '2026-03-01', 'open', 1),
  ('29111111-1111-1111-1111-111111111111', '29111111-2222-2222-2222-222222222223', '2026-03-01', 'open', 1);

SELECT is(
  (SELECT count(*)::int FROM public.reviews
    WHERE shift_id = '29111111-7777-7777-7777-777777777773' AND kind = 'late_manual' AND status = 'open'),
  1,
  'example-4 late return opens a pending late_manual review'
);

SELECT set_config('request.jwt.claims', '{"sub":"29111111-c111-c111-c111-c11111111111","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '29111111-c111-c111-c111-c11111111111', true);
SET LOCAL ROLE authenticated;

SELECT ok(
  (public.check_close('29111111-1111-1111-1111-111111111111', '29111111-2222-2222-2222-222222222221', '2026-03-01')->>'ok')::boolean,
  'eligible branch can close March'
);
SELECT ok(
  (public.check_close('29111111-1111-1111-1111-111111111111', '29111111-2222-2222-2222-222222222222', '2026-03-01')->>'ok')::boolean IS NOT TRUE,
  'missing OUT blocks the incomplete branch'
);
SELECT ok(
  (public.check_close('29111111-1111-1111-1111-111111111111', '29111111-2222-2222-2222-222222222223', '2026-03-01')->>'ok')::boolean IS NOT TRUE,
  'pending manual lateness blocks the late branch'
);
SELECT ok(
  (public.close_month('29111111-1111-1111-1111-111111111111', '29111111-2222-2222-2222-222222222221', '2026-03-01', 1)->>'ok')::boolean,
  'only the eligible branch closes'
);
SELECT ok(
  (public.close_month('29111111-1111-1111-1111-111111111111', '29111111-2222-2222-2222-222222222222', '2026-03-01', 1)->>'ok')::boolean IS NOT TRUE,
  'missing OUT branch close is refused'
);

SELECT lives_ok(
  $$SELECT public.manual_punch(
      '29111111-1111-1111-1111-111111111111',
      '29111111-3333-3333-3333-333333333332',
      'OUT',
      (SELECT missing_out_at FROM t29_clock),
      'resolve missing out',
      '29111111-7777-7777-7777-777777777772'
    )$$,
  'missing OUT is resolved with a next-day exit'
);

SELECT ok(
  (public.check_close('29111111-1111-1111-1111-111111111111', '29111111-2222-2222-2222-222222222222', '2026-03-01')->>'ok')::boolean,
  'after resolving missing OUT the branch can close'
);

SELECT lives_ok(
  $$SELECT public.resolve_review(
      '29111111-1111-1111-1111-111111111111',
      (SELECT id FROM public.reviews WHERE shift_id = '29111111-7777-7777-7777-777777777773' AND kind = 'late_manual' AND status = 'open' LIMIT 1),
      '{"late_us":1200000000}'::jsonb,
      'manager late decision'
    )$$,
  'late_manual review can be resolved when it exists'
);

SELECT ok(
  (public.check_close('29111111-1111-1111-1111-111111111111', '29111111-2222-2222-2222-222222222223', '2026-03-01')->>'ok')::boolean,
  'after resolving lateness the late branch can close'
);

RESET ROLE;

CREATE TEMP TABLE t30_out AS
SELECT id, version, occurred_at FROM public.punches
WHERE shift_id = '29111111-7777-7777-7777-777777777771' AND action = 'OUT';
GRANT SELECT ON t30_out TO authenticated;

CREATE TEMP TABLE t30_close AS
SELECT c.id, c.revision, c.snapshot
FROM public.closures c
JOIN public.branch_periods bp ON bp.company_id = c.company_id AND bp.id = c.period_id
WHERE bp.branch_id = '29111111-2222-2222-2222-222222222221' AND bp.month_start = '2026-03-01';
GRANT SELECT ON t30_close TO authenticated;

SET LOCAL ROLE authenticated;

SELECT throws_ok(
  $$SELECT public.amend_punch(
      '29111111-1111-1111-1111-111111111111',
      (SELECT id FROM t30_out),
      1,
      'OUT',
      (SELECT closed_fix FROM t29_clock),
      false,
      'closed month edit'
    )$$,
  'P0001',
  'period_closed',
  'correction on a closed month is rejected'
);

RESET ROLE;

SELECT is(
  (SELECT occurred_at FROM public.punches WHERE id = (SELECT id FROM t30_out)),
  (SELECT occurred_at FROM t30_out),
  'rejected closed-month correction leaves the punch unchanged'
);
SELECT is(
  (SELECT version FROM public.punches WHERE id = (SELECT id FROM t30_out)),
  1,
  'rejected closed-month correction leaves version unchanged'
);

SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.reopen_month(
      '29111111-1111-1111-1111-111111111111',
      (SELECT id FROM t30_close),
      '   '
    )$$,
  'P0001',
  'reason_required',
  'reopen without a reason is rejected'
);

SELECT lives_ok(
  $$SELECT public.reopen_month(
      '29111111-1111-1111-1111-111111111111',
      (SELECT id FROM t30_close),
      'documented reopen for correction'
    )$$,
  'documented reopen succeeds'
);

SELECT lives_ok(
  $$SELECT public.amend_punch(
      '29111111-1111-1111-1111-111111111111',
      (SELECT id FROM t30_out),
      1,
      'OUT',
      (SELECT closed_fix FROM t29_clock),
      false,
      'correction after reopen'
    )$$,
  'correction succeeds after documented reopen'
);
RESET ROLE;

SELECT is(
  (SELECT reopen_reason FROM public.closures WHERE id = (SELECT id FROM t30_close)),
  'documented reopen for correction',
  'prior closure keeps the documented reopen reason'
);
SELECT ok(
  (SELECT snapshot IS NOT NULL AND reopened_at IS NOT NULL FROM public.closures WHERE id = (SELECT id FROM t30_close)),
  'prior closure snapshot and reopen stamp are preserved'
);
SELECT is(
  (SELECT count(*)::int FROM public.closures WHERE id = (SELECT id FROM t30_close)),
  1,
  'reopen does not delete the prior closure row'
);

SELECT * FROM finish();
ROLLBACK;
