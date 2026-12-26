BEGIN;
SELECT plan(6);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  'f1111111-f111-f111-f111-f11111111111',
  'authenticated', 'authenticated', 'cron-owner@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('f1111111-1111-1111-1111-111111111111', 'f1111111-f111-f111-f111-f11111111111', 'Cron Co');

INSERT INTO public.branches (company_id, id, name, latitude, longitude)
VALUES
('f1111111-1111-1111-1111-111111111111', 'f2222222-2222-2222-2222-222222222221', 'From', 30.04, 31.23),
('f1111111-1111-1111-1111-111111111111', 'f2222222-2222-2222-2222-222222222223', 'To', 30.05, 31.24);

INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES ('f1111111-1111-1111-1111-111111111111', 'f3333333-3333-3333-3333-333333333331', '000401', 'Cron Emp');

INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES (
  'f1111111-1111-1111-1111-111111111111',
  'f5555555-5555-5555-5555-555555555551',
  'f3333333-3333-3333-3333-333333333331',
  'f2222222-2222-2222-2222-222222222221',
  daterange('2026-01-01', NULL, '[)'),
  'hire'
);

INSERT INTO public.shift_instances (
  company_id, id, assignment_id, employee_id, branch_id, workday, starts_at, ends_at, day_kind
) VALUES (
  'f1111111-1111-1111-1111-111111111111',
  '77777777-7777-7777-7777-777777777771',
  'f5555555-5555-5555-5555-555555555551',
  'f3333333-3333-3333-3333-333333333331',
  'f2222222-2222-2222-2222-222222222221',
  private.cairo_date(now()) - 1,
  now() - interval '10 hours',
  now() - interval '2 hours',
  'work'
);

INSERT INTO public.punches (
  company_id, id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
) VALUES (
  'f1111111-1111-1111-1111-111111111111',
  '88888888-8888-8888-8888-888888888881',
  'f3333333-3333-3333-3333-333333333331',
  'f2222222-2222-2222-2222-222222222221',
  'f5555555-5555-5555-5555-555555555551',
  '77777777-7777-7777-7777-777777777771',
  'IN', now() - interval '9 hours', 'manual',
  'f1111111-f111-f111-f111-f11111111111', 'seed open in'
);

INSERT INTO public.intervals (company_id, employee_id, shift_id, entry_id, state, started_at)
VALUES (
  'f1111111-1111-1111-1111-111111111111',
  'f3333333-3333-3333-3333-333333333331',
  '77777777-7777-7777-7777-777777777771',
  '88888888-8888-8888-8888-888888888881',
  'open', now() - interval '9 hours'
);

INSERT INTO public.transfers (
  company_id, employee_id, from_assignment_id, to_branch_id, effective_on, state
) VALUES (
  'f1111111-1111-1111-1111-111111111111',
  'f3333333-3333-3333-3333-333333333331',
  'f5555555-5555-5555-5555-555555555551',
  'f2222222-2222-2222-2222-222222222223',
  private.cairo_date(now()),
  'pending'
);

INSERT INTO public.sessions (company_id, branch_id, validity, state)
VALUES (
  'f1111111-1111-1111-1111-111111111111',
  'f2222222-2222-2222-2222-222222222221',
  tstzrange(now() - interval '1 hour', now() + interval '10 minutes', '[)'),
  'active'
);

INSERT INTO public.report_runs (
  company_id, report_type, filters, filter_key, source_versions, initiated_by, request_id, row_count, status
) VALUES (
  'f1111111-1111-1111-1111-111111111111', 'days', '{}'::jsonb, 'days:seed', '{}'::jsonb,
  'f1111111-f111-f111-f111-f11111111111', '99999999-9999-9999-9999-999999999991', 0, 'success'
);

SELECT lives_ok($$SELECT private.recover_due_work('f1111111-1111-1111-1111-111111111111')$$, 'recovery runs');

SELECT is(
  (SELECT count(*)::int FROM public.alerts WHERE source_key = 'shift_end:77777777-7777-7777-7777-777777777771' AND resolved_at IS NULL),
  1,
  'shift end raises one missing-out alert'
);

SELECT lives_ok($$SELECT private.recover_due_work('f1111111-1111-1111-1111-111111111111')$$, 'recovery is idempotent');

SELECT is(
  (SELECT count(*)::int FROM public.alerts WHERE source_key = 'shift_end:77777777-7777-7777-7777-777777777771' AND resolved_at IS NULL),
  1,
  'recovery does not duplicate alerts'
);

SELECT is(
  (SELECT state FROM public.transfers WHERE employee_id = 'f3333333-3333-3333-3333-333333333331'),
  'blocked',
  'open attendance blocks transfer'
);

SELECT is(
  (SELECT count(*)::int FROM public.report_runs WHERE company_id = 'f1111111-1111-1111-1111-111111111111'),
  1,
  'recovery does not refresh reports'
);

SELECT * FROM finish();
ROLLBACK;
