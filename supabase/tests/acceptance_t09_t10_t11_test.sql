BEGIN;
SELECT plan(13);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES
(
  '00000000-0000-0000-0000-000000000000',
  '10aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'authenticated', 'authenticated', 'acc-t10-a@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  '10aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2',
  'authenticated', 'authenticated', 'acc-t10-b@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'T10 Co');
INSERT INTO public.branches (company_id, id, name, latitude, longitude, location_required)
VALUES ('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10cccccc-cccc-cccc-cccc-ccccccccccc1', 'HQ', 30.0444, 31.2357, false);
INSERT INTO public.employees (company_id, id, employee_code, name) VALUES
('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10dddddd-dddd-dddd-dddd-ddddddddddd1', '883001', 'Service Emp'),
('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10dddddd-dddd-dddd-dddd-ddddddddddd2', '883002', 'Policy Emp'),
('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10dddddd-dddd-dddd-dddd-ddddddddddd3', '883003', 'Stop Emp');
INSERT INTO public.employee_secrets (company_id, employee_id, pin_hash, credential_version) VALUES
('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10dddddd-dddd-dddd-dddd-ddddddddddd1', extensions.crypt('123456', extensions.gen_salt('bf')), 1),
('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10dddddd-dddd-dddd-dddd-ddddddddddd2', extensions.crypt('123456', extensions.gen_salt('bf')), 1),
('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10dddddd-dddd-dddd-dddd-ddddddddddd3', extensions.crypt('123456', extensions.gen_salt('bf')), 1);
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason) VALUES
('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10eeeeee-eeee-eeee-eeee-eeeeeeeeeee1', '10dddddd-dddd-dddd-dddd-ddddddddddd1', '10cccccc-cccc-cccc-cccc-ccccccccccc1', daterange(private.cairo_date(now()) - 2, private.cairo_date(now()) + 1, '[)'), 'hire'),
('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', '10dddddd-dddd-dddd-dddd-ddddddddddd2', '10cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-01-01', NULL, '[)'), 'hire'),
('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10eeeeee-eeee-eeee-eeee-eeeeeeeeeee3', '10dddddd-dddd-dddd-dddd-ddddddddddd3', '10cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-01-01', NULL, '[)'), 'hire');
INSERT INTO public.schedule_versions (company_id, active_dates, week_pattern, timezone) VALUES
('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', daterange('2026-01-01', NULL, '[)'),
 '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
 'Africa/Cairo');
INSERT INTO public.sessions (company_id, id, branch_id, validity, state)
VALUES ('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10ffffff-ffff-ffff-ffff-fffffffffff1', '10cccccc-cccc-cccc-cccc-ccccccccccc1', tstzrange(now() - interval '1 hour', now() + interval '12 hours', '[)'), 'active');
INSERT INTO public.policy_versions (company_id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng)
VALUES ('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10cccccc-cccc-cccc-cccc-ccccccccccc1', '10ffffff-ffff-ffff-ffff-fffffffffff1', 1, false, false, 30.0444, 31.2357);

SELECT set_config('request.jwt.claims', '{"sub":"10aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '10aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.issue_qr('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10cccccc-cccc-cccc-cccc-ccccccccccc1')$$,
  'T09 issuing a sticker succeeds'
);
RESET ROLE;
UPDATE public.sessions
SET validity = tstzrange(now() - interval '3 hours', now() - interval '1 hour', '[)'),
    state = 'expired'
WHERE id = '10ffffff-ffff-ffff-ffff-fffffffffff1';
INSERT INTO public.sessions (company_id, id, branch_id, validity, state)
VALUES ('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10ffffff-ffff-ffff-ffff-fffffffffff2', '10cccccc-cccc-cccc-cccc-ccccccccccc1', tstzrange(now() - interval '10 minutes', now() + interval '12 hours', '[)'), 'active');
INSERT INTO public.policy_versions (company_id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng)
VALUES ('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10cccccc-cccc-cccc-cccc-ccccccccccc1', '10ffffff-ffff-ffff-ffff-fffffffffff2', 1, false, false, 30.0444, 31.2357);
SET LOCAL ROLE authenticated;
SELECT is(
  (public.current_qr('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10cccccc-cccc-cccc-cccc-ccccccccccc1')->>'issued')::boolean,
  true,
  'T09 the same sticker stays issued after a later session'
);
RESET ROLE;
SELECT is(
  (SELECT count(*)::int FROM public.branch_tokens WHERE branch_id = '10cccccc-cccc-cccc-cccc-ccccccccccc1' AND revoked_at IS NULL),
  1,
  'T09 session renewal does not rotate the branch sticker'
);

CREATE TEMP TABLE t10_clock AS
SELECT CASE
  WHEN private.cairo_date(now() - interval '20 hours') < private.cairo_date(now())
    THEN now() - interval '20 hours'
  ELSE now() - interval '23 hours 50 minutes'
END AS started_at;

INSERT INTO public.punches (
  company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
) VALUES (
  '10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10dddddd-dddd-dddd-dddd-ddddddddddd1',
  '10cccccc-cccc-cccc-cccc-ccccccccccc1', '10eeeeee-eeee-eeee-eeee-eeeeeeeeeee1',
  (private.ensure_shift('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10dddddd-dddd-dddd-dddd-ddddddddddd1', (SELECT started_at FROM t10_clock))).id,
  'IN', (SELECT started_at FROM t10_clock), 'manual', '10aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'open before service end'
);
SELECT private.rebuild_shift(
  '10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  (SELECT shift_id FROM public.punches WHERE employee_id = '10dddddd-dddd-dddd-dddd-ddddddddddd1' AND action = 'IN')
);
UPDATE public.assignments
SET active_dates = daterange(private.cairo_date(now()) - 2, private.cairo_date(now()), '[)')
WHERE id = '10eeeeee-eeee-eeee-eeee-eeeeeeeeeee1';

SELECT is(
  public.employee_prepare_punch('10000000-0000-0000-0000-000000000001', '883001', '123456', 'IN')->>'error',
  'in_not_allowed',
  'T10 ended service alone blocks a new IN while the session is live'
);
SELECT ok(
  (public.employee_prepare_punch('10000000-0000-0000-0000-000000000002', '883001', '123456', 'OUT')->>'ok')::boolean,
  'T10 ended service still allows completing an eligible open OUT'
);

UPDATE public.punches
SET occurred_at = now() - interval '25 hours'
WHERE employee_id = '10dddddd-dddd-dddd-dddd-ddddddddddd1' AND action = 'IN';
UPDATE public.intervals
SET started_at = now() - interval '25 hours'
WHERE employee_id = '10dddddd-dddd-dddd-dddd-ddddddddddd1' AND state = 'open';
UPDATE public.sessions
SET validity = tstzrange(now() - interval '3 hours', now() - interval '1 hour', '[)')
WHERE id = '10ffffff-ffff-ffff-ffff-fffffffffff2';
SELECT is(
  public.employee_prepare_punch('10000000-0000-0000-0000-000000000003', '883001', '123456', 'OUT')->>'error',
  'out_not_allowed',
  'T10 ended service and expired session together block OUT after eligibility closes'
);

UPDATE public.sessions
SET validity = tstzrange(now() - interval '1 hour', now() + interval '12 hours', '[)'),
    state = 'active'
WHERE id = '10ffffff-ffff-ffff-ffff-fffffffffff2';

CREATE TEMP TABLE policy_prep AS
SELECT public.employee_prepare_punch('10000000-0000-0000-0000-000000000004', '883002', '123456', 'IN') AS body;
INSERT INTO public.policy_versions (company_id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng)
VALUES ('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10cccccc-cccc-cccc-cccc-ccccccccccc1', '10ffffff-ffff-ffff-ffff-fffffffffff2', 2, true, false, 30.0444, 31.2357);
SELECT is(
  public.employee_record_punch(
    '10000000-0000-0000-0000-000000000004',
    (SELECT body->>'challenge' FROM policy_prep)
  )->>'error',
  'policy_changed',
  'T10 a policy change between prepare and save is rejected'
);
SELECT is(
  (SELECT count(*)::int FROM public.punches WHERE employee_id = '10dddddd-dddd-dddd-dddd-ddddddddddd2'),
  0,
  'T10 a policy change does not save a punch'
);

UPDATE public.sessions
SET state = 'stopped', stopped_at = now()
WHERE id = '10ffffff-ffff-ffff-ffff-fffffffffff2';
SELECT is(
  public.employee_prepare_punch('10000000-0000-0000-0000-000000000005', '883003', '123456', 'IN')->>'error',
  'session_stopped',
  'T11 manual stop outranks a live session and blocks IN'
);
UPDATE public.sessions
SET state = 'active', stopped_at = NULL
WHERE id = '10ffffff-ffff-ffff-ffff-fffffffffff2';
INSERT INTO public.policy_versions (company_id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng)
VALUES ('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '10cccccc-cccc-cccc-cccc-ccccccccccc1', '10ffffff-ffff-ffff-ffff-fffffffffff2', 3, false, false, 30.0444, 31.2357);
SELECT ok(
  (public.employee_prepare_punch('10000000-0000-0000-0000-000000000006', '883003', '123456', 'IN')->>'ok')::boolean,
  'T11 resume restores punch preparation'
);

SELECT set_config('request.jwt.claims', '{"sub":"10aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '10aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.read_dashboard('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1')$$,
  '42501',
  NULL,
  'T16 another manager cannot read the dashboard RPC'
);
SELECT throws_ok(
  $$SELECT public.export_csv('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '00000000-0000-0000-0000-000000000099', '{}'::jsonb)$$,
  '42501',
  NULL,
  'T16 another manager cannot export CSV'
);
RESET ROLE;
SET LOCAL ROLE anon;
SELECT throws_ok(
  $$SELECT public.read_dashboard('10bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1')$$,
  '42501',
  NULL,
  'T16 an anonymous client cannot read the dashboard RPC'
);
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
