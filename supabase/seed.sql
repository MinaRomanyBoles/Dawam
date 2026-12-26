-- Synthetic local seed. No real people, Google, or SMTP secrets.

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change_token_new, email_change
) VALUES
(
  '00000000-0000-0000-0000-000000000000',
  'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'authenticated', 'authenticated', 'manager.a@example.test',
  extensions.crypt('LocalTest-A1', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{"display_name":"Manager A"}',
  now(), now(), '', '', '', ''
),
(
  '00000000-0000-0000-0000-000000000000',
  'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2',
  'authenticated', 'authenticated', 'manager.b@example.test',
  extensions.crypt('LocalTest-B1', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{"display_name":"Manager B"}',
  now(), now(), '', '', '', ''
);

INSERT INTO auth.identities (
  id, user_id, identity_data, provider, provider_id, last_sign_in_at, created_at, updated_at
) VALUES
(
  'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  '{"sub":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","email":"manager.a@example.test"}',
  'email', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', now(), now(), now()
),
(
  'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2',
  'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2',
  '{"sub":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2","email":"manager.b@example.test"}',
  'email', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', now(), now(), now()
);

INSERT INTO public.companies (id, owner_id, name) VALUES
('11111111-1111-1111-1111-111111111111', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'Nile Demo Co'),
('44444444-4444-4444-4444-444444444444', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', 'Delta Demo Co');

INSERT INTO public.branches (company_id, id, name, latitude, longitude, location_required) VALUES
('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222221', 'Cairo HQ', 30.044420, 31.235712, true),
('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222223', 'Giza Yard', 30.013056, 31.208853, true),
('44444444-4444-4444-4444-444444444444', '22222222-2222-2222-2222-222222222222', 'Alex Dock', 31.200092, 29.918739, true);

INSERT INTO public.departments (company_id, id, branch_id, name) VALUES
('11111111-1111-1111-1111-111111111111', '12121212-1212-1212-1212-121212121211', '22222222-2222-2222-2222-222222222221', 'Ops'),
('44444444-4444-4444-4444-444444444444', '12121212-1212-1212-1212-121212121212', '22222222-2222-2222-2222-222222222222', 'Ops');

INSERT INTO public.employees (company_id, id, employee_code, name) VALUES
('11111111-1111-1111-1111-111111111111', '33333333-3333-3333-3333-333333333331', '000001', 'Seed Employee 000001'),
('11111111-1111-1111-1111-111111111111', '33333333-3333-3333-3333-333333333333', '000002', 'Seed Employee 000002'),
('44444444-4444-4444-4444-444444444444', '33333333-3333-3333-3333-333333333332', '000101', 'Seed Employee 000101');

INSERT INTO public.employee_secrets (company_id, employee_id, pin_hash, credential_version) VALUES
('11111111-1111-1111-1111-111111111111', '33333333-3333-3333-3333-333333333331', extensions.crypt('123456', extensions.gen_salt('bf')), 1),
('11111111-1111-1111-1111-111111111111', '33333333-3333-3333-3333-333333333333', extensions.crypt('234567', extensions.gen_salt('bf')), 1),
('44444444-4444-4444-4444-444444444444', '33333333-3333-3333-3333-333333333332', extensions.crypt('345678', extensions.gen_salt('bf')), 1);

INSERT INTO public.assignments (company_id, id, employee_id, branch_id, department_id, active_dates, entry_reason) VALUES
('11111111-1111-1111-1111-111111111111', '55555555-5555-5555-5555-555555555551', '33333333-3333-3333-3333-333333333331', '22222222-2222-2222-2222-222222222221', '12121212-1212-1212-1212-121212121211', daterange('2026-01-01', NULL, '[)'), 'hire'),
('11111111-1111-1111-1111-111111111111', '55555555-5555-5555-5555-555555555553', '33333333-3333-3333-3333-333333333333', '22222222-2222-2222-2222-222222222223', NULL, daterange('2026-01-01', NULL, '[)'), 'hire'),
('44444444-4444-4444-4444-444444444444', '55555555-5555-5555-5555-555555555552', '33333333-3333-3333-3333-333333333332', '22222222-2222-2222-2222-222222222222', '12121212-1212-1212-1212-121212121212', daterange('2026-01-01', NULL, '[)'), 'hire');

INSERT INTO public.schedule_versions (company_id, branch_id, employee_id, active_dates, week_pattern, timezone) VALUES
(
  '11111111-1111-1111-1111-111111111111', NULL, NULL, daterange('2026-01-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":null,"7":null}'::jsonb,
  'Africa/Cairo'
),
(
  '44444444-4444-4444-4444-444444444444', NULL, NULL, daterange('2026-01-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":null,"7":null}'::jsonb,
  'Africa/Cairo'
);

INSERT INTO public.branch_periods (company_id, branch_id, month_start) VALUES
('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222221', '2026-12-01'),
('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222223', '2026-12-01'),
('44444444-4444-4444-4444-444444444444', '22222222-2222-2222-2222-222222222222', '2026-12-01');
