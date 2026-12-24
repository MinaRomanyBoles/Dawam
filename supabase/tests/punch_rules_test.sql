BEGIN;
SELECT plan(12);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  'e1111111-e111-e111-e111-e11111111111',
  'authenticated', 'authenticated', 'punch-owner@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('e1111111-1111-1111-1111-111111111111', 'e1111111-e111-e111-e111-e11111111111', 'Punch Co');

INSERT INTO public.branches (company_id, id, name, latitude, longitude, location_required)
VALUES ('e1111111-1111-1111-1111-111111111111', 'e2222222-2222-2222-2222-222222222221', 'HQ', 30.0444, 31.2357, true);

INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES ('e1111111-1111-1111-1111-111111111111', 'e3333333-3333-3333-3333-333333333331', '000301', 'Punch Emp');

INSERT INTO public.employee_secrets (company_id, employee_id, pin_hash, credential_version)
VALUES ('e1111111-1111-1111-1111-111111111111', 'e3333333-3333-3333-3333-333333333331', extensions.crypt('123456', extensions.gen_salt('bf')), 1);

INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES (
  'e1111111-1111-1111-1111-111111111111',
  'e5555555-5555-5555-5555-555555555551',
  'e3333333-3333-3333-3333-333333333331',
  'e2222222-2222-2222-2222-222222222221',
  daterange('2026-01-01', NULL, '[)'),
  'hire'
);

INSERT INTO public.schedule_versions (company_id, active_dates, week_pattern, timezone)
VALUES (
  'e1111111-1111-1111-1111-111111111111',
  daterange('2026-01-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
);

INSERT INTO public.sessions (company_id, id, branch_id, validity, state)
VALUES (
  'e1111111-1111-1111-1111-111111111111',
  'e6666666-6666-6666-6666-666666666661',
  'e2222222-2222-2222-2222-222222222221',
  tstzrange(now() - interval '1 hour', now() + interval '8 hours', '[)'),
  'active'
);

INSERT INTO public.policy_versions (
  company_id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng
) VALUES (
  'e1111111-1111-1111-1111-111111111111',
  'e2222222-2222-2222-2222-222222222221',
  'e6666666-6666-6666-6666-666666666661',
  1, false, true, 30.0444, 31.2357
);

SELECT is(
  (SELECT pin_hash = extensions.crypt('123456', pin_hash) FROM public.employee_secrets WHERE employee_id = 'e3333333-3333-3333-3333-333333333331'),
  true,
  'pin stored as bcrypt hash'
);

SELECT ok(
  (SELECT pin_hash !~ '123456' FROM public.employee_secrets WHERE employee_id = 'e3333333-3333-3333-3333-333333333331'),
  'pin plaintext is not stored'
);

CREATE TEMP TABLE punch_flow AS
SELECT public.employee_prepare_punch('aaaaaaaa-0000-0000-0000-000000000001', '000301', '123456', 'IN') AS prep;

SELECT ok((SELECT (prep->>'ok')::boolean FROM punch_flow), 'prepare succeeds after identity');

SELECT ok(
  (public.employee_record_punch(
    'aaaaaaaa-0000-0000-0000-000000000001',
    (SELECT prep->>'challenge' FROM punch_flow),
    NULL, 30.0444, 31.2357, 8, now()
  )->>'accepted')::boolean,
  'record accepts inclusive 50m and fresh location'
);

SELECT is(
  (public.employee_prepare_punch('aaaaaaaa-0000-0000-0000-000000000001', '000301', '123456', 'IN')->>'replay')::boolean,
  true,
  'same request_id after identity returns previous receipt'
);

SELECT is(
  (SELECT count(*)::int FROM public.punches WHERE employee_id = 'e3333333-3333-3333-3333-333333333331'),
  1,
  'replay does not insert a second punch'
);

SELECT is(
  public.employee_prepare_punch('aaaaaaaa-0000-0000-0000-000000000099', '000301', '123456', 'OUT')->>'error',
  'cooldown',
  'new punch before 5 minutes is rejected'
);

SELECT is(
  (SELECT count(*)::int FROM public.punches WHERE employee_id = 'e3333333-3333-3333-3333-333333333331'),
  1,
  'cooldown rejection does not add a punch'
);

UPDATE public.punches SET occurred_at = now() - interval '6 minutes';
CREATE TEMP TABLE punch_far AS
SELECT public.employee_prepare_punch('aaaaaaaa-0000-0000-0000-000000000002', '000301', '123456', 'OUT') AS prep;

SELECT is(
  public.employee_record_punch(
    'aaaaaaaa-0000-0000-0000-000000000002',
    (SELECT prep->>'challenge' FROM punch_far),
    NULL, 30.0449, 31.2357, 8, now()
  )->>'error',
  'location_outside',
  'distance above 50m rejected before rounding'
);

CREATE TEMP TABLE punch_stale AS
SELECT public.employee_prepare_punch('aaaaaaaa-0000-0000-0000-000000000003', '000301', '123456', 'OUT') AS prep;

SELECT is(
  public.employee_record_punch(
    'aaaaaaaa-0000-0000-0000-000000000003',
    (SELECT prep->>'challenge' FROM punch_stale),
    NULL, 30.0444, 31.2357, 8, now() - interval '61 seconds'
  )->>'error',
  'location_stale',
  'location older than 60 seconds rejected'
);

SELECT ok(
  private.haversine_m(30.0444, 31.2357, 30.0444, 31.2357) <= 50,
  'zero distance accepted'
);

SELECT is(
  public.employee_prepare_punch(gen_random_uuid(), '009999', '000000', 'IN')->>'error',
  'verification_failed',
  'generic failure before identity proof'
);

SELECT * FROM finish();
ROLLBACK;
