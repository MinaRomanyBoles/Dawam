BEGIN;
SELECT plan(4);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  'a1111111-a111-a111-a111-a11111111111',
  'authenticated', 'authenticated', 'close-owner@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('a1111111-1111-1111-1111-111111111111', 'a1111111-a111-a111-a111-a11111111111', 'Close Co');

INSERT INTO public.branches (company_id, id, name, latitude, longitude)
VALUES
  ('a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222221', 'Clean', 30.04, 31.23),
  ('a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', 'OpenOut', 30.05, 31.24);

INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES
  ('a1111111-1111-1111-1111-111111111111', 'a3333333-3333-3333-3333-333333333331', '000601', 'Clean Emp'),
  ('a1111111-1111-1111-1111-111111111111', 'a3333333-3333-3333-3333-333333333332', '000602', 'Open Emp');

INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES
  ('a1111111-1111-1111-1111-111111111111', 'a5555555-5555-5555-5555-555555555551', 'a3333333-3333-3333-3333-333333333331', 'a2222222-2222-2222-2222-222222222221', daterange('2026-03-02', '2026-03-03', '[)'), 'hire'),
  ('a1111111-1111-1111-1111-111111111111', 'a5555555-5555-5555-5555-555555555552', 'a3333333-3333-3333-3333-333333333332', 'a2222222-2222-2222-2222-222222222222', daterange('2026-03-31', '2026-04-01', '[)'), 'hire');

INSERT INTO public.schedule_versions (company_id, branch_id, active_dates, week_pattern, timezone) VALUES
(
  'a1111111-1111-1111-1111-111111111111',
  'a2222222-2222-2222-2222-222222222221',
  daterange('2026-03-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
),
(
  'a1111111-1111-1111-1111-111111111111',
  'a2222222-2222-2222-2222-222222222222',
  daterange('2026-03-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"22:00","end":"06:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
);

INSERT INTO public.shift_instances (
  company_id, id, assignment_id, employee_id, branch_id, workday, starts_at, ends_at, day_kind, flags, rule_snapshot
) VALUES
(
  'a1111111-1111-1111-1111-111111111111',
  'a7777777-7777-7777-7777-777777777771',
  'a5555555-5555-5555-5555-555555555551',
  'a3333333-3333-3333-3333-333333333331',
  'a2222222-2222-2222-2222-222222222221',
  '2026-03-02',
  private.cairo_ts('2026-03-02', '09:00'),
  private.cairo_ts('2026-03-02', '17:00'),
  'work', '{}'::jsonb, '{}'::jsonb
),
(
  'a1111111-1111-1111-1111-111111111111',
  'a7777777-7777-7777-7777-777777777772',
  'a5555555-5555-5555-5555-555555555552',
  'a3333333-3333-3333-3333-333333333332',
  'a2222222-2222-2222-2222-222222222222',
  '2026-03-31',
  private.cairo_ts('2026-03-31', '22:00'),
  private.cairo_ts('2026-04-01', '06:00'),
  'work', '{}'::jsonb, '{}'::jsonb
);

INSERT INTO public.punches (
  company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
) VALUES (
  'a1111111-1111-1111-1111-111111111111',
  'a3333333-3333-3333-3333-333333333332',
  'a2222222-2222-2222-2222-222222222222',
  'a5555555-5555-5555-5555-555555555552',
  'a7777777-7777-7777-7777-777777777772',
  'IN',
  private.cairo_ts('2026-03-31', '22:05'),
  'manual',
  'a1111111-a111-a111-a111-a11111111111',
  'open attendance'
);

SELECT private.rebuild_shift('a1111111-1111-1111-1111-111111111111', 'a7777777-7777-7777-7777-777777777771');
SELECT private.rebuild_shift('a1111111-1111-1111-1111-111111111111', 'a7777777-7777-7777-7777-777777777772');

INSERT INTO public.branch_periods (company_id, branch_id, month_start, state, source_version)
VALUES
  ('a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222221', '2026-03-01', 'open', 1),
  ('a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', '2026-03-01', 'open', 1);

SELECT set_config('request.jwt.claims', '{"sub":"a1111111-a111-a111-a111-a11111111111","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', 'a1111111-a111-a111-a111-a11111111111', true);
SET LOCAL ROLE authenticated;

SELECT ok(
  (public.check_close('a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222221', '2026-03-01')->>'ok')::boolean,
  'clean branch can close March'
);

SELECT ok(
  (public.check_close('a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', '2026-03-01')->>'ok')::boolean IS NOT TRUE,
  'branch with missing OUT cannot close'
);

SELECT ok(
  (public.close_month('a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222221', '2026-03-01', 1)->>'ok')::boolean,
  'clean branch close succeeds'
);

SELECT ok(
  (public.close_month('a1111111-1111-1111-1111-111111111111', 'a2222222-2222-2222-2222-222222222222', '2026-03-01', 1)->>'ok')::boolean IS NOT TRUE,
  'incomplete overnight branch close is refused'
);

SELECT * FROM finish();
ROLLBACK;
