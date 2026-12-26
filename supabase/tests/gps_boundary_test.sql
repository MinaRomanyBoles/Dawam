BEGIN;
SELECT plan(15);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  'f1111111-f111-f111-f111-f11111111111',
  'authenticated', 'authenticated', 'gps-owner@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('f1111111-1111-1111-1111-111111111111', 'f1111111-f111-f111-f111-f11111111111', 'GPS Co');

INSERT INTO public.branches (company_id, id, name, latitude, longitude, location_required)
VALUES ('f1111111-1111-1111-1111-111111111111', 'f2222222-2222-2222-2222-222222222221', 'HQ', 30.0444, 31.2357, true);

INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES ('f1111111-1111-1111-1111-111111111111', 'f3333333-3333-3333-3333-333333333331', '000401', 'GPS Emp');

INSERT INTO public.employee_secrets (company_id, employee_id, pin_hash, credential_version)
VALUES ('f1111111-1111-1111-1111-111111111111', 'f3333333-3333-3333-3333-333333333331', extensions.crypt('123456', extensions.gen_salt('bf')), 1);

INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES (
  'f1111111-1111-1111-1111-111111111111',
  'f5555555-5555-5555-5555-555555555551',
  'f3333333-3333-3333-3333-333333333331',
  'f2222222-2222-2222-2222-222222222221',
  daterange('2026-01-01', NULL, '[)'),
  'hire'
);

INSERT INTO public.schedule_versions (company_id, active_dates, week_pattern, timezone)
VALUES (
  'f1111111-1111-1111-1111-111111111111',
  daterange('2026-01-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
);

INSERT INTO public.sessions (company_id, id, branch_id, validity, state)
VALUES (
  'f1111111-1111-1111-1111-111111111111',
  'f6666666-6666-6666-6666-666666666661',
  'f2222222-2222-2222-2222-222222222221',
  tstzrange(now() - interval '1 hour', now() + interval '8 hours', '[)'),
  'active'
);

INSERT INTO public.policy_versions (
  company_id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng
) VALUES (
  'f1111111-1111-1111-1111-111111111111',
  'f2222222-2222-2222-2222-222222222221',
  'f6666666-6666-6666-6666-666666666661',
  1, false, true, 30.0444, 31.2357
);

CREATE TEMP TABLE gps_points AS
SELECT
  30.0448496::float8 AS lat_50,
  30.0448498::float8 AS lat_5001;

SELECT ok(
  private.haversine_m(30.0444, 31.2357, (SELECT lat_50 FROM gps_points), 31.2357) <= 50,
  'constructed 50 m point is within the inclusive radius'
);

SELECT ok(
  private.haversine_m(30.0444, 31.2357, (SELECT lat_5001 FROM gps_points), 31.2357) > 50
  AND private.haversine_m(30.0444, 31.2357, (SELECT lat_5001 FROM gps_points), 31.2357) < 50.02,
  'constructed 50.01 m point exceeds the radius before rounding'
);

CREATE TEMP TABLE gps_in_50 AS
SELECT public.employee_prepare_punch('bbbbbbbb-0000-0000-0000-000000000001', '000401', '123456', 'IN') AS prep;

SELECT ok(
  (public.employee_record_punch(
    'bbbbbbbb-0000-0000-0000-000000000001',
    (SELECT prep->>'challenge' FROM gps_in_50),
    NULL, (SELECT lat_50 FROM gps_points), 31.2357, 8, now()
  )->>'accepted')::boolean,
  '50 m inclusive boundary is accepted'
);

UPDATE public.punches SET occurred_at = now() - interval '6 minutes';

CREATE TEMP TABLE gps_out_5001 AS
SELECT public.employee_prepare_punch('bbbbbbbb-0000-0000-0000-000000000002', '000401', '123456', 'OUT') AS prep;

CREATE TEMP TABLE gps_reject AS
SELECT public.employee_record_punch(
  'bbbbbbbb-0000-0000-0000-000000000002',
  (SELECT prep->>'challenge' FROM gps_out_5001),
  NULL, (SELECT lat_5001 FROM gps_points), 31.2357, 8, now()
) AS result;

SELECT is((SELECT result->>'error' FROM gps_reject), 'location_outside', '50.01 m is rejected before rounding');
SELECT ok((SELECT result ? 'distance_m' FROM gps_reject), 'rejection returns permitted distance');
SELECT ok(
  (SELECT result->>'distance_m' FROM gps_reject) !~ '30\\.|31\\.',
  'rejection payload does not include raw coordinates'
);
SELECT is(
  (SELECT count(*)::int FROM public.punches WHERE employee_id = 'f3333333-3333-3333-3333-333333333331'),
  1,
  'outside rejection does not insert a punch'
);
SELECT is(
  (SELECT count(*)::int FROM public.location_evidence e
     JOIN public.punch_attempts a ON a.id = e.attempt_id
    WHERE a.request_id = 'bbbbbbbb-0000-0000-0000-000000000002' AND e.verdict = 'rejected'),
  1,
  'outside rejection stores private evidence'
);

CREATE TEMP TABLE gps_after_reject AS
SELECT public.employee_prepare_punch('bbbbbbbb-0000-0000-0000-000000000003', '000401', '123456', 'OUT') AS prep;

SELECT ok(
  (SELECT (prep->>'ok')::boolean FROM gps_after_reject),
  'rejection does not start a success cooldown'
);

SELECT ok(
  (public.employee_record_punch(
    'bbbbbbbb-0000-0000-0000-000000000003',
    (SELECT prep->>'challenge' FROM gps_after_reject),
    NULL, 30.0444, 31.2357, 8, now() - interval '60 seconds'
  )->>'accepted')::boolean,
  '60 second age inclusive boundary is accepted'
);

UPDATE public.punches SET occurred_at = now() - interval '6 minutes';

CREATE TEMP TABLE gps_stale AS
SELECT public.employee_prepare_punch('bbbbbbbb-0000-0000-0000-000000000004', '000401', '123456', 'OUT') AS prep;

SELECT is(
  public.employee_record_punch(
    'bbbbbbbb-0000-0000-0000-000000000004',
    (SELECT prep->>'challenge' FROM gps_stale),
    NULL, 30.0444, 31.2357, 8, now() - interval '61 seconds'
  )->>'error',
  'location_stale',
  '61 second age is rejected'
);

SELECT is(
  (SELECT count(*)::int FROM public.punches WHERE employee_id = 'f3333333-3333-3333-3333-333333333331' AND action = 'OUT'),
  1,
  'stale rejection does not add another OUT'
);

SELECT set_config('request.jwt.claims', '{"sub":"f1111111-f111-f111-f111-f11111111111","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT count(*) FROM public.location_evidence$$,
  '42501',
  NULL,
  'owning manager cannot read raw location evidence'
);
RESET ROLE;
SELECT ok(
  (SELECT count(*)::int FROM public.location_evidence WHERE company_id = 'f1111111-1111-1111-1111-111111111111') >= 1,
  'rejection evidence remains stored for privileged review'
);
SET LOCAL ROLE anon;
SELECT throws_ok(
  $$SELECT lat FROM public.location_evidence$$,
  '42501',
  NULL,
  'anon cannot read location evidence'
);

SELECT * FROM finish();
ROLLBACK;
