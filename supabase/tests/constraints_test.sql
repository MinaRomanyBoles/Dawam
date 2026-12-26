BEGIN;
SELECT plan(12);

SELECT has_table('public', 'companies', 'companies');
SELECT has_table('public', 'report_rows', 'report_rows');

SELECT is(
  (SELECT count(*)::int FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'
     AND table_name IN (
       'companies','branches','departments','employees','employee_secrets','assignments','transfers',
       'schedule_versions','exceptions','shift_instances','branch_tokens','sessions','policy_versions',
       'punch_attempts','location_evidence','punches','punch_revisions','intervals','reviews',
       'operational_days','alerts','audit_events','branch_periods','closures','report_runs','report_rows'
     )),
  26,
  'exactly 26 public business tables'
);

SELECT is(
  (SELECT count(*)::int FROM information_schema.tables
   WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  26,
  'no extra public base tables'
);

SELECT has_table('private', 'punch_challenges', 'punch_challenges');
SELECT has_table('private', 'punch_rate_limits', 'punch_rate_limits');

-- Fixture company/employee for uniqueness and overlap.
INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  'c1111111-c111-c111-c111-c11111111111',
  'authenticated', 'authenticated', 'constraint-owner@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('c1111111-1111-1111-1111-111111111111', 'c1111111-c111-c111-c111-c11111111111', 'Constraint Co');

INSERT INTO public.branches (company_id, id, name, latitude, longitude)
VALUES ('c1111111-1111-1111-1111-111111111111', 'c2222222-2222-2222-2222-222222222221', 'HQ', 30.0444, 31.2357);

INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES ('c1111111-1111-1111-1111-111111111111', 'c3333333-3333-3333-3333-333333333331', '000077', 'Code Keep');

SELECT throws_ok(
  $$INSERT INTO public.employees (company_id, employee_code, name)
    VALUES ('c1111111-1111-1111-1111-111111111111', '000077', 'Dup')$$,
  '23505',
  NULL,
  'employee_code is globally unique and keeps leading zeros'
);

SELECT is(
  (SELECT employee_code FROM public.employees WHERE id = 'c3333333-3333-3333-3333-333333333331'),
  '000077',
  'leading zeros preserved'
);

INSERT INTO public.assignments (company_id, employee_id, branch_id, active_dates, entry_reason)
VALUES (
  'c1111111-1111-1111-1111-111111111111',
  'c3333333-3333-3333-3333-333333333331',
  'c2222222-2222-2222-2222-222222222221',
  daterange('2026-01-01', '2026-06-01', '[)'),
  'hire'
);

SELECT throws_ok(
  $$INSERT INTO public.assignments (company_id, employee_id, branch_id, active_dates, entry_reason)
    VALUES (
      'c1111111-1111-1111-1111-111111111111',
      'c3333333-3333-3333-3333-333333333331',
      'c2222222-2222-2222-2222-222222222221',
      daterange('2026-05-01', '2026-08-01', '[)'),
      'hire'
    )$$,
  '23P01',
  NULL,
  'overlapping assignments rejected'
);

INSERT INTO public.sessions (company_id, branch_id, validity, state)
VALUES (
  'c1111111-1111-1111-1111-111111111111',
  'c2222222-2222-2222-2222-222222222221',
  tstzrange(now(), now() + interval '2 hours', '[)'),
  'active'
);

SELECT throws_ok(
  $$INSERT INTO public.sessions (company_id, branch_id, validity, state)
    VALUES (
      'c1111111-1111-1111-1111-111111111111',
      'c2222222-2222-2222-2222-222222222221',
      tstzrange(now() + interval '30 minutes', now() + interval '3 hours', '[)'),
      'active'
    )$$,
  '23P01',
  NULL,
  'overlapping active sessions rejected'
);

INSERT INTO public.branch_tokens (company_id, branch_id, token_digest)
VALUES ('c1111111-1111-1111-1111-111111111111', 'c2222222-2222-2222-2222-222222222221', 'digest-a');

SELECT throws_ok(
  $$INSERT INTO public.branch_tokens (company_id, branch_id, token_digest)
    VALUES ('c1111111-1111-1111-1111-111111111111', 'c2222222-2222-2222-2222-222222222221', 'digest-b')$$,
  '23505',
  NULL,
  'only one active branch token'
);

SELECT ok(
  (SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE relname = 'employees' AND relnamespace = 'public'::regnamespace),
  'employees has RLS and FORCE RLS'
);

SELECT * FROM finish();
ROLLBACK;
