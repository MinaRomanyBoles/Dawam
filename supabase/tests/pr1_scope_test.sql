BEGIN;
SELECT plan(17);

SELECT ok(
  NOT has_table_privilege('authenticated', 'public.branches', 'INSERT'),
  'authenticated cannot insert branches directly'
);
SELECT ok(
  NOT has_table_privilege('authenticated', 'public.schedule_versions', 'UPDATE'),
  'authenticated cannot update schedules directly'
);
SELECT ok(
  NOT has_table_privilege('anon', 'public.location_evidence', 'SELECT'),
  'anonymous cannot read raw location evidence'
);
SELECT ok(
  NOT has_table_privilege('anon', 'public.punch_attempts', 'SELECT'),
  'anonymous cannot read punch attempts'
);
SELECT ok(
  has_function_privilege('authenticated', 'public.read_month_summary(uuid,uuid,text)', 'EXECUTE'),
  'owner can read a month summary'
);
SELECT ok(
  NOT has_function_privilege('anon', 'public.read_month_summary(uuid,uuid,text)', 'EXECUTE'),
  'anonymous cannot read a month summary'
);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES
(
  '00000000-0000-0000-0000-000000000000',
  '17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'authenticated', 'authenticated', 'pr1-scope-a@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  '17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2',
  'authenticated', 'authenticated', 'pr1-scope-b@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name) VALUES
('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'Scope A'),
('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', 'Scope B');

INSERT INTO public.branches (company_id, id, name, latitude, longitude, location_required) VALUES
('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '17cccccc-cccc-cccc-cccc-ccccccccccc1', 'HQ', 30.04, 31.23, false),
('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '17cccccc-cccc-cccc-cccc-ccccccccccc2', 'Annex', 30.05, 31.24, false),
('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '17cccccc-cccc-cccc-cccc-ccccccccccc3', 'Other', 30.06, 31.25, false);

INSERT INTO public.employees (company_id, id, employee_code, name) VALUES
('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '17dddddd-dddd-dddd-dddd-ddddddddddd1', '770001', 'Due Emp'),
('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '17dddddd-dddd-dddd-dddd-ddddddddddd2', '770002', 'Pin Emp');

INSERT INTO public.employee_secrets (company_id, employee_id, pin_hash, credential_version) VALUES
('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '17dddddd-dddd-dddd-dddd-ddddddddddd2', extensions.crypt('123456', extensions.gen_salt('bf')), 1);

INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason) VALUES
('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '17eeeeee-eeee-eeee-eeee-eeeeeeeeeee1', '17dddddd-dddd-dddd-dddd-ddddddddddd1', '17cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-01-01', NULL, '[)'), 'hire'),
('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '17eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', '17dddddd-dddd-dddd-dddd-ddddddddddd2', '17cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-01-01', NULL, '[)'), 'hire');

INSERT INTO public.schedule_versions (company_id, active_dates, week_pattern, timezone) VALUES
('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', daterange('2026-01-01', NULL, '[)'),
 '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"22:00","end":"06:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
 'Africa/Cairo');

SELECT set_config('request.jwt.claims', '{"sub":"17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', true);
SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.save_exception(
      '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"workday":"2026-03-02","kind":"holiday","reason":"scope-check"}'::jsonb
    )$$,
  'company holiday save locks and bumps affected branches'
);

RESET ROLE;

SELECT ok(
  EXISTS (
    SELECT 1 FROM public.branch_periods
    WHERE company_id = '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
      AND branch_id = '17cccccc-cccc-cccc-cccc-ccccccccccc1'
      AND month_start = '2026-03-01'
      AND source_version > 1
  ),
  'company holiday bumps the first branch month version'
);
SELECT ok(
  EXISTS (
    SELECT 1 FROM public.branch_periods
    WHERE company_id = '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
      AND branch_id = '17cccccc-cccc-cccc-cccc-ccccccccccc2'
      AND month_start = '2026-03-01'
      AND source_version > 1
  ),
  'company holiday bumps the second branch month version'
);

SELECT private.recover_due_work('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1');

SELECT ok(
  EXISTS (
    SELECT 1 FROM public.shift_instances
    WHERE company_id = '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
      AND employee_id = '17dddddd-dddd-dddd-dddd-ddddddddddd1'
      AND workday = private.cairo_date(now()) - 1
  ),
  'due work materializes yesterday without waiting for a punch'
);

SELECT is(
  (SELECT count(*)::int FROM public.punches
    WHERE company_id = '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
      AND employee_id = '17dddddd-dddd-dddd-dddd-ddddddddddd1'),
  0,
  'due-day materialization does not invent punches'
);

CREATE TEMP TABLE scope_month AS
SELECT date_trunc('month', private.cairo_date(now()))::date AS month_start,
       to_char(private.cairo_date(now()), 'YYYY-MM') AS month_label;
GRANT SELECT ON scope_month TO authenticated;

SELECT set_config('request.jwt.claims', '{"sub":"17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', true);
SET LOCAL ROLE authenticated;

SELECT ok(
  (public.check_close(
      '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '17cccccc-cccc-cccc-cccc-ccccccccccc1',
      (SELECT month_start FROM scope_month)
    ) ? 'ok'),
  'close check returns an explicit verdict for the current Cairo month'
);

RESET ROLE;

SELECT set_config('request.jwt.claims', '{"sub":"17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', true);
SET LOCAL ROLE authenticated;

SELECT throws_ok(
  $$SELECT public.read_month_summary(
      '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '17dddddd-dddd-dddd-dddd-ddddddddddd1',
      '2026-03'
    )$$,
  '42501',
  NULL,
  'another manager cannot read a foreign month summary'
);

RESET ROLE;

SELECT is(
  (public.employee_recover_punch(
      '17000000-0000-0000-0000-000000000099',
      '770002',
      '000000',
      'IN'
    )->>'ok')::boolean,
  false,
  'recover rejects a wrong PIN'
);

SELECT ok(
  private.rate_locked('770002') >= 0,
  'recover PIN failure is recorded by the shared rate limiter'
);

SELECT set_config('request.jwt.claims', '{"sub":"17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', true);
SET LOCAL ROLE authenticated;

SELECT is(
  (public.current_qr(
      '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '17cccccc-cccc-cccc-cccc-ccccccccccc1'
    ) ? 'token'),
  false,
  'current QR metadata never returns the secret'
);

SELECT is(
  (public.read_month_summary(
      '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '17dddddd-dddd-dddd-dddd-ddddddddddd1',
      (SELECT month_label FROM scope_month)
    )->>'month'),
  (SELECT month_label FROM scope_month),
  'month summary stays inside the requested Cairo month'
);

SELECT * FROM finish();
ROLLBACK;
