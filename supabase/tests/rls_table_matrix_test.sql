BEGIN;
SELECT plan(32);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES
(
  '00000000-0000-0000-0000-000000000000',
  '31aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'authenticated', 'authenticated', 'matrix-a@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  '31aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2',
  'authenticated', 'authenticated', 'matrix-b@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name) VALUES
('31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '31aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'Matrix A'),
('31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '31aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', 'Matrix B');
INSERT INTO public.branches (company_id, id, name) VALUES
('31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '31cccccc-cccc-cccc-cccc-ccccccccccc1', 'A HQ'),
('31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '31cccccc-cccc-cccc-cccc-ccccccccccc2', 'B HQ');
INSERT INTO public.departments (company_id, id, branch_id, name) VALUES
('31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '31dddddd-dddd-dddd-dddd-ddddddddddd2', '31cccccc-cccc-cccc-cccc-ccccccccccc2', 'B Dept');
INSERT INTO public.employees (company_id, id, employee_code, name) VALUES
('31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '31eeeeee-eeee-eeee-eeee-eeeeeeeeeee1', '881101', 'A Emp'),
('31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '31eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', '881102', 'B Emp');
INSERT INTO public.employee_secrets (company_id, employee_id, pin_hash, credential_version) VALUES
('31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '31eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', extensions.crypt('123456', extensions.gen_salt('bf')), 1);
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason) VALUES
('31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '31ffffff-ffff-ffff-ffff-fffffffffff2', '31eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', '31cccccc-cccc-cccc-cccc-ccccccccccc2', daterange('2026-01-01', NULL, '[)'), 'hire');
INSERT INTO public.branch_tokens (company_id, branch_id, token_digest) VALUES
('31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '31cccccc-cccc-cccc-cccc-ccccccccccc2', 'digest-b');

SELECT is(
  (SELECT count(*)::int FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE'),
  26,
  'public schema still has 26 work tables'
);
SELECT is(
  (SELECT count(*)::int FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public' AND c.relkind = 'r' AND c.relrowsecurity),
  26,
  'RLS is enabled on all 26 public tables'
);

SELECT set_config('request.jwt.claims', '{"sub":"31aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '31aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', true);
SET LOCAL ROLE authenticated;

SELECT is((SELECT count(*)::int FROM public.companies WHERE id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read company B');
SELECT is((SELECT count(*)::int FROM public.branches WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B branches');
SELECT is((SELECT count(*)::int FROM public.departments WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B departments');
SELECT is((SELECT count(*)::int FROM public.employees WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B employees');
SELECT is((SELECT count(*)::int FROM public.assignments WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B assignments');
SELECT is((SELECT count(*)::int FROM public.transfers WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B transfers');
SELECT is((SELECT count(*)::int FROM public.schedule_versions WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B schedules');
SELECT is((SELECT count(*)::int FROM public.exceptions WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B exceptions');
SELECT is((SELECT count(*)::int FROM public.shift_instances WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B shifts');
SELECT is((SELECT count(*)::int FROM public.sessions WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B sessions');
SELECT is((SELECT count(*)::int FROM public.policy_versions WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B policies');
SELECT is((SELECT count(*)::int FROM public.punches WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B punches');
SELECT is((SELECT count(*)::int FROM public.punch_revisions WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B revisions');
SELECT is((SELECT count(*)::int FROM public.intervals WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B intervals');
SELECT is((SELECT count(*)::int FROM public.reviews WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B reviews');
SELECT is((SELECT count(*)::int FROM public.operational_days WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B days');
SELECT is((SELECT count(*)::int FROM public.alerts WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B alerts');
SELECT is((SELECT count(*)::int FROM public.audit_events WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B audit');
SELECT is((SELECT count(*)::int FROM public.branch_periods WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B periods');
SELECT is((SELECT count(*)::int FROM public.closures WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B closures');
SELECT is((SELECT count(*)::int FROM public.report_runs WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B report runs');
SELECT is((SELECT count(*)::int FROM public.report_rows WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2'), 0, 'A cannot read B report rows');

SELECT throws_ok($$SELECT pin_hash FROM public.employee_secrets$$, '42501', NULL, 'A cannot read employee secrets');
SELECT throws_ok($$SELECT * FROM public.punch_attempts$$, '42501', NULL, 'A cannot read punch attempts');
SELECT throws_ok($$SELECT * FROM public.location_evidence$$, '42501', NULL, 'A cannot read location evidence');
SELECT throws_ok($$SELECT token_digest FROM public.branch_tokens$$, '42501', NULL, 'A cannot read token digest');
SELECT throws_ok(
  $$SELECT public.read_dashboard('31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2')$$,
  '42501',
  NULL,
  'A cannot read B dashboard'
);

RESET ROLE;
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT count(*) FROM public.employees$$, '42501', NULL, 'anon cannot read employees');
SELECT throws_ok($$SELECT count(*) FROM public.punches$$, '42501', NULL, 'anon cannot read punches');

RESET ROLE;
SELECT ok(
  NOT has_schema_privilege('authenticated', 'private', 'USAGE'),
  'authenticated has no private schema usage'
);

SELECT * FROM finish();
ROLLBACK;
