BEGIN;
SELECT plan(18);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  '31aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'authenticated', 'authenticated', 'receipt-branch@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '31aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'Receipt Branch Co');

INSERT INTO public.branches (company_id, id, name, latitude, longitude)
VALUES (
  '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '31cccccc-cccc-cccc-cccc-ccccccccccc1',
  'Cairo HQ Original',
  30.0444,
  31.2357
);

INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES (
  '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '31dddddd-dddd-dddd-dddd-ddddddddddd1',
  '931001',
  'Nadia'
);

INSERT INTO public.employee_secrets (company_id, employee_id, pin_hash)
VALUES (
  '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '31dddddd-dddd-dddd-dddd-ddddddddddd1',
  extensions.crypt('654321', extensions.gen_salt('bf'))
);

INSERT INTO public.assignments (company_id, employee_id, branch_id, active_dates)
VALUES (
  '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '31dddddd-dddd-dddd-dddd-ddddddddddd1',
  '31cccccc-cccc-cccc-cccc-ccccccccccc1',
  daterange((now() AT TIME ZONE 'Africa/Cairo')::date - 7, NULL, '[)')
);

INSERT INTO public.schedule_versions (company_id, branch_id, active_dates, week_pattern)
VALUES (
  '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '31cccccc-cccc-cccc-cccc-ccccccccccc1',
  daterange((now() AT TIME ZONE 'Africa/Cairo')::date - 7, NULL, '[)'),
  '{
    "0":{"type":"work","start":"00:00","end":"23:59"},
    "1":{"type":"work","start":"00:00","end":"23:59"},
    "2":{"type":"work","start":"00:00","end":"23:59"},
    "3":{"type":"work","start":"00:00","end":"23:59"},
    "4":{"type":"work","start":"00:00","end":"23:59"},
    "5":{"type":"work","start":"00:00","end":"23:59"},
    "6":{"type":"work","start":"00:00","end":"23:59"}
  }'::jsonb
);

INSERT INTO public.sessions (company_id, id, branch_id, state, validity)
VALUES (
  '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '31eeeeee-eeee-eeee-eeee-eeeeeeeeeee1',
  '31cccccc-cccc-cccc-cccc-ccccccccccc1',
  'active',
  tstzrange(now() - interval '1 hour', NULL, '[)')
);

INSERT INTO public.policy_versions (company_id, id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng)
VALUES (
  '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '31ffffff-ffff-ffff-ffff-fffffffffff1',
  '31cccccc-cccc-cccc-cccc-ccccccccccc1',
  '31eeeeee-eeee-eeee-eeee-eeeeeeeeeee1',
  1,
  false,
  false,
  30.0444,
  31.2357
);

CREATE TEMP TABLE _receipt_ctx AS
SELECT
  '31000000-0000-0000-0000-000000000001'::uuid AS req_id,
  public.employee_prepare_punch(
    '31000000-0000-0000-0000-000000000001'::uuid,
    '931001',
    '654321',
    'IN'
  ) AS prep;

SELECT is((SELECT (prep->>'ok')::boolean FROM _receipt_ctx), true, 'prepare succeeds');

CREATE TEMP TABLE _first_rec AS
SELECT public.employee_record_punch(
  (SELECT req_id FROM _receipt_ctx),
  (SELECT prep->>'challenge' FROM _receipt_ctx)
) AS body;

SELECT is((SELECT (body->>'accepted')::boolean FROM _first_rec), true, 'first record accepted');
SELECT is((SELECT body->>'branch_name' FROM _first_rec), 'Cairo HQ Original', 'first record includes branch_name');
SELECT is((SELECT body->'receipt'->>'branch_name' FROM _first_rec), 'Cairo HQ Original', 'first nested receipt includes branch_name');
SELECT is((SELECT body->>'employee_code' FROM _first_rec), '931001', 'first record includes employee_code');

-- Rename the branch after the punch is stored; historical receipts must stay stable.
UPDATE public.branches
SET name = 'Cairo HQ Renamed'
WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
  AND id = '31cccccc-cccc-cccc-cccc-ccccccccccc1';

CREATE TEMP TABLE _record_replay AS
SELECT public.employee_record_punch(
  (SELECT req_id FROM _receipt_ctx),
  (SELECT prep->>'challenge' FROM _receipt_ctx)
) AS body;

SELECT is((SELECT (body->>'replay')::boolean FROM _record_replay), true, 'record replay sets replay=true');
SELECT is((SELECT body->>'punch_id' FROM _record_replay), (SELECT body->>'punch_id' FROM _first_rec), 'record replay returns original punch_id');
SELECT is((SELECT body->>'occurred_at' FROM _record_replay), (SELECT body->>'occurred_at' FROM _first_rec), 'record replay returns original occurred_at');
SELECT is((SELECT body->>'branch_name' FROM _record_replay), 'Cairo HQ Original', 'record replay preserves original branch_name after rename');
SELECT is((SELECT body->'receipt'->>'branch_name' FROM _record_replay), 'Cairo HQ Original', 'record replay nested receipt preserves original branch_name');

CREATE TEMP TABLE _prepare_replay AS
SELECT public.employee_prepare_punch(
  (SELECT req_id FROM _receipt_ctx),
  '931001',
  '654321',
  'IN'
) AS body;

SELECT is((SELECT (body->>'replay')::boolean FROM _prepare_replay), true, 'prepare replay sets replay=true');
SELECT is((SELECT body->>'punch_id' FROM _prepare_replay), (SELECT body->>'punch_id' FROM _first_rec), 'prepare replay returns original punch_id');
SELECT is((SELECT body->>'employee_code' FROM _prepare_replay), '931001', 'prepare replay includes employee_code');
SELECT is((SELECT body->>'branch_name' FROM _prepare_replay), 'Cairo HQ Original', 'prepare replay preserves original branch_name after rename');

CREATE TEMP TABLE _recover_rec AS
SELECT public.employee_recover_punch(
  (SELECT req_id FROM _receipt_ctx),
  '931001',
  '654321',
  'IN'
) AS body;

SELECT is((SELECT body->>'punch_id' FROM _recover_rec), (SELECT body->>'punch_id' FROM _first_rec), 'recover returns original punch_id');
SELECT is((SELECT body->>'occurred_at' FROM _recover_rec), (SELECT body->>'occurred_at' FROM _first_rec), 'recover returns original occurred_at');
SELECT is((SELECT body->>'branch_name' FROM _recover_rec), 'Cairo HQ Original', 'recover preserves original branch_name after rename');

-- Legacy fallback: a historical punch row with NULL branch_name falls back to current branch record.
UPDATE public.punches
SET branch_name = NULL
WHERE company_id = '31bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
  AND id = (SELECT (body->>'punch_id')::uuid FROM _first_rec);

SELECT is(
  public.employee_recover_punch(
    (SELECT req_id FROM _receipt_ctx),
    '931001',
    '654321',
    'IN'
  )->>'branch_name',
  'Cairo HQ Renamed',
  'legacy NULL branch_name safely falls back to branch table'
);

SELECT * FROM finish();
ROLLBACK;
