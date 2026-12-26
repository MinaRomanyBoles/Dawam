BEGIN;
SELECT plan(10);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES
(
  '00000000-0000-0000-0000-000000000000',
  'd1111111-d111-d111-d111-d11111111111',
  'authenticated', 'authenticated', 'rls-a@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  'd2222222-d222-d222-d222-d22222222222',
  'authenticated', 'authenticated', 'rls-b@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name) VALUES
('d1111111-1111-1111-1111-111111111111', 'd1111111-d111-d111-d111-d11111111111', 'Company A'),
('d1111111-1111-1111-1111-111111111112', 'd1111111-d111-d111-d111-d11111111111', 'Company A2'),
('d4444444-4444-4444-4444-444444444444', 'd2222222-d222-d222-d222-d22222222222', 'Company B');

INSERT INTO public.branches (company_id, id, name, latitude, longitude) VALUES
('d1111111-1111-1111-1111-111111111111', 'd2222222-2222-2222-2222-222222222221', 'A HQ', 30.04, 31.23),
('d4444444-4444-4444-4444-444444444444', 'd2222222-2222-2222-2222-222222222222', 'B HQ', 30.05, 31.24);

INSERT INTO public.employees (company_id, id, employee_code, name) VALUES
('d1111111-1111-1111-1111-111111111111', 'd3333333-3333-3333-3333-333333333331', '900101', 'Emp A'),
('d4444444-4444-4444-4444-444444444444', 'd3333333-3333-3333-3333-333333333332', '900202', 'Emp B');

INSERT INTO public.employee_secrets (company_id, employee_id, pin_hash, credential_version) VALUES
('d1111111-1111-1111-1111-111111111111', 'd3333333-3333-3333-3333-333333333331', extensions.crypt('123456', extensions.gen_salt('bf')), 1),
('d4444444-4444-4444-4444-444444444444', 'd3333333-3333-3333-3333-333333333332', extensions.crypt('654321', extensions.gen_salt('bf')), 1);

INSERT INTO public.branch_tokens (company_id, branch_id, token_digest) VALUES
('d1111111-1111-1111-1111-111111111111', 'd2222222-2222-2222-2222-222222222221', 'secret-digest-a');

SELECT set_config('request.jwt.claims', '{"sub":"d1111111-d111-d111-d111-d11111111111","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', 'd1111111-d111-d111-d111-d11111111111', true);
SET LOCAL ROLE authenticated;

SELECT is((SELECT count(*)::int FROM public.companies), 2, 'owner sees both owned companies');
SELECT is((SELECT count(*)::int FROM public.employees WHERE company_id = 'd1111111-1111-1111-1111-111111111111'), 1, 'owner sees own employees');
SELECT is((SELECT count(*)::int FROM public.employees WHERE company_id = 'd4444444-4444-4444-4444-444444444444'), 0, 'owner cannot see other company employees');

SELECT throws_ok(
  $$SELECT pin_hash FROM public.employee_secrets$$,
  '42501',
  NULL,
  'manager cannot select employee_secrets'
);

SELECT throws_ok(
  $$SELECT token_digest FROM public.branch_tokens$$,
  '42501',
  NULL,
  'manager cannot select token digest'
);

SELECT set_config('request.jwt.claims', '{"sub":"d2222222-d222-d222-d222-d22222222222","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', 'd2222222-d222-d222-d222-d22222222222', true);

SELECT is((SELECT count(*)::int FROM public.companies), 1, 'second manager sees only own company');
SELECT is((SELECT count(*)::int FROM public.branches WHERE company_id = 'd1111111-1111-1111-1111-111111111111'), 0, 'second manager cannot read company A branches');

SELECT throws_ok(
  $$SELECT public.read_dashboard('d1111111-1111-1111-1111-111111111111')$$,
  '42501',
  NULL,
  'RPC refuses another company'
);

RESET ROLE;
SET LOCAL ROLE anon;
SELECT throws_ok(
  $$SELECT count(*) FROM public.companies$$,
  '42501',
  NULL,
  'anon has no table access'
);

RESET ROLE;
SELECT ok(
  (SELECT relrowsecurity FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public' AND c.relname = 'report_runs'),
  'report_runs rls enabled'
);

SELECT * FROM finish();
ROLLBACK;
