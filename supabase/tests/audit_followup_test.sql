BEGIN;
SELECT plan(3);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  '39aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'authenticated', 'authenticated', 'audit-followup@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name) VALUES
('39bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '39aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'Followup Co');

INSERT INTO public.branches (company_id, id, name, latitude, longitude, location_required) VALUES
('39bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '39cccccc-cccc-cccc-cccc-ccccccccccc1', 'HQ', 30.0444, 31.2357, false),
('39bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '39cccccc-cccc-cccc-cccc-ccccccccccc2', 'Site', 30.0500, 31.2400, false);

INSERT INTO public.employees (company_id, id, employee_code, name) VALUES
('39bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '39dddddd-dddd-dddd-dddd-ddddddddddd1', '000123', 'Follow Emp');

INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason) VALUES
('39bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '39eeeeee-eeee-eeee-eeee-eeeeeeeeeee1', '39dddddd-dddd-dddd-dddd-ddddddddddd1', '39cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-01-01', NULL, '[)'), 'hire');

INSERT INTO public.transfers (
  company_id, id, employee_id, from_assignment_id, to_branch_id, effective_on, state
) VALUES (
  '39bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '39ffffff-ffff-ffff-ffff-fffffffffff1',
  '39dddddd-dddd-dddd-dddd-ddddddddddd1',
  '39eeeeee-eeee-eeee-eeee-eeeeeeeeeee1',
  '39cccccc-cccc-cccc-cccc-ccccccccccc2',
  private.cairo_date(now()),
  'pending'
);

INSERT INTO public.branch_periods (company_id, branch_id, month_start, state, source_version)
VALUES (
  '39bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '39cccccc-cccc-cccc-cccc-ccccccccccc1',
  date_trunc('month', private.cairo_date(now()))::date,
  'closed',
  1
);

SELECT lives_ok(
  $$SELECT private.apply_due_transfers('39bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1')$$,
  'due transfer evaluation runs when a month is closed'
);

SELECT is(
  (SELECT state FROM public.transfers WHERE id = '39ffffff-ffff-ffff-ffff-fffffffffff1'),
  'blocked',
  'closed-month transfer stays blocked'
);

SELECT is(
  (SELECT count(*)::integer FROM public.assignments WHERE employee_id = '39dddddd-dddd-dddd-dddd-ddddddddddd1'),
  1,
  'closed-month transfer does not rewrite assignments'
);

SELECT * FROM finish();
ROLLBACK;
