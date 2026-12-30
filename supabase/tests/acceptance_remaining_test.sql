BEGIN;
SELECT plan(57);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES
(
  '00000000-0000-0000-0000-000000000000',
  '34aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'authenticated', 'authenticated', 'acc-remain-a@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  '34aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2',
  'authenticated', 'authenticated', 'acc-remain-b@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name) VALUES
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'Remain A'),
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '34aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', 'Remain B');

INSERT INTO public.branches (company_id, id, name, latitude, longitude, location_required) VALUES
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34cccccc-cccc-cccc-cccc-ccccccccccc1', 'HQ', 30.0444, 31.2357, false),
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34cccccc-cccc-cccc-cccc-ccccccccccc2', 'Annex', 30.05, 31.24, false),
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '34cccccc-cccc-cccc-cccc-ccccccccccc3', 'Other', 30.06, 31.25, false);

INSERT INTO public.employees (company_id, id, employee_code, name) VALUES
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd1', '880001', 'Pin Emp'),
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd2', '880002', 'Move Emp'),
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd3', '880003', 'Session Emp'),
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd4', '880004', 'Pair Emp'),
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd5', '880005', 'Day Emp'),
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '34dddddd-dddd-dddd-dddd-ddddddddddd6', '880099', 'Other Emp');

INSERT INTO public.employee_secrets (company_id, employee_id, pin_hash, credential_version) VALUES
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd1', extensions.crypt('123456', extensions.gen_salt('bf')), 1),
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd3', extensions.crypt('123456', extensions.gen_salt('bf')), 1),
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd4', extensions.crypt('123456', extensions.gen_salt('bf')), 1);

INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason) VALUES
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee1', '34dddddd-dddd-dddd-dddd-ddddddddddd1', '34cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-01-01', NULL, '[)'), 'hire'),
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', '34dddddd-dddd-dddd-dddd-ddddddddddd2', '34cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-01-01', NULL, '[)'), 'hire'),
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee3', '34dddddd-dddd-dddd-dddd-ddddddddddd3', '34cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-01-01', NULL, '[)'), 'hire'),
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee4', '34dddddd-dddd-dddd-dddd-ddddddddddd4', '34cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-01-01', NULL, '[)'), 'hire'),
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee5', '34dddddd-dddd-dddd-dddd-ddddddddddd5', '34cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-01-01', NULL, '[)'), 'hire');

INSERT INTO public.schedule_versions (company_id, active_dates, week_pattern, timezone) VALUES
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', daterange('2026-01-01', NULL, '[)'),
 '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":null,"6":null,"7":{"start":"09:00","end":"17:00"}}'::jsonb,
 'Africa/Cairo');

INSERT INTO public.sessions (company_id, id, branch_id, validity, state) VALUES
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34ffffff-ffff-ffff-ffff-fffffffffff1', '34cccccc-cccc-cccc-cccc-ccccccccccc1', tstzrange(now() - interval '1 hour', now() + interval '12 hours', '[)'), 'active');

INSERT INTO public.policy_versions (company_id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng) VALUES
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34cccccc-cccc-cccc-cccc-ccccccccccc1', '34ffffff-ffff-ffff-ffff-fffffffffff1', 1, false, false, 30.0444, 31.2357);

SELECT throws_ok(
  $$INSERT INTO public.employees (company_id, id, employee_code, name)
    VALUES ('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', gen_random_uuid(), '880001', 'Dup')$$,
  '23505',
  NULL,
  'T04 duplicate employee codes are rejected globally'
);

CREATE TEMP TABLE t05_prep AS
SELECT public.employee_prepare_punch('34000000-0000-0000-0000-000000000001', '880001', '123456', 'IN') AS prep;

SELECT is(
  (SELECT branch_id FROM private.punch_challenges WHERE request_id = '34000000-0000-0000-0000-000000000001'),
  '34cccccc-cccc-cccc-cccc-ccccccccccc1'::uuid,
  'T04 disabled QR still binds the employee code to the assigned branch'
);

SELECT set_config('request.jwt.claims', '{"sub":"34aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '34aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', true);
SET LOCAL ROLE authenticated;

CREATE TEMP TABLE t05_reset AS
SELECT public.reset_pin('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd1') AS body;

SELECT is((SELECT length(body->>'pin') FROM t05_reset), 6, 'T05 reset returns a 6-digit PIN once');
SELECT is((SELECT (body->>'credential_version')::int FROM t05_reset), 2, 'T05 reset increments credential version');

RESET ROLE;

SELECT ok(
  (SELECT pin_hash IS DISTINCT FROM '123456' AND pin_hash !~ (SELECT body->>'pin' FROM t05_reset)
     FROM public.employee_secrets WHERE employee_id = '34dddddd-dddd-dddd-dddd-ddddddddddd1'),
  'T05 stored secret is not the plaintext PIN'
);

SELECT is(
  public.employee_record_punch(
    '34000000-0000-0000-0000-000000000001',
    (SELECT prep->>'challenge' FROM t05_prep),
    NULL, NULL, NULL, NULL, NULL
  )->>'error',
  'challenge_invalid',
  'T05 previous challenge is invalid after PIN reset'
);

SET LOCAL ROLE authenticated;

CREATE TEMP TABLE t06_preview AS
SELECT public.preview_import(
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '[{"name":"","employee_code":"880001","branch_id":"34cccccc-cccc-cccc-cccc-ccccccccccc1"},{"name":"Ok","employee_code":"889001","branch_id":"34cccccc-cccc-cccc-cccc-ccccccccccc1"},{"name":"Dup","employee_code":"889001","branch_id":"34cccccc-cccc-cccc-cccc-ccccccccccc1"}]'::jsonb,
  NULL
) AS body;

SELECT is((SELECT (body->>'ok')::boolean FROM t06_preview), false, 'T06 preview rejects a mixed invalid batch');
SELECT ok(
  (SELECT body->'errors' @> '[{"row":1,"error":"name_required"}]'::jsonb FROM t06_preview),
  'T06 preview reports the empty name row'
);
SELECT ok(
  (SELECT body->'errors' @> '[{"row":1,"error":"employee_code_taken"}]'::jsonb FROM t06_preview),
  'T06 preview reports a globally taken code'
);
SELECT ok(
  (SELECT body->'errors' @> '[{"row":3,"error":"duplicate_in_file"}]'::jsonb FROM t06_preview),
  'T06 preview reports a duplicate code inside the file'
);

SELECT is(
  (public.commit_import(
    '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    '[{"name":"","employee_code":"880001","branch_id":"34cccccc-cccc-cccc-cccc-ccccccccccc1"},{"name":"Ok","employee_code":"889001","branch_id":"34cccccc-cccc-cccc-cccc-ccccccccccc1"},{"name":"Dup","employee_code":"889001","branch_id":"34cccccc-cccc-cccc-cccc-ccccccccccc1"}]'::jsonb,
    (SELECT body->>'preview_key' FROM t06_preview)
  )->>'ok')::boolean,
  false,
  'T06 commit refuses a failed preview'
);

RESET ROLE;
SELECT is(
  (SELECT count(*)::int FROM public.employees WHERE company_id = '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'),
  5,
  'T06 failed import inserts no employees'
);

SET LOCAL ROLE authenticated;
CREATE TEMP TABLE t06_nobranch AS
SELECT public.preview_import(
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '[{"name":"No Branch","employee_code":"889123"}]'::jsonb
) AS body;
SELECT is((SELECT (body->>'ok')::boolean FROM t06_nobranch), false, 'T06 preview rejects a row without a resolvable branch');

CREATE TEMP TABLE t06_ok AS
SELECT public.preview_import(
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '[{"name":"Zero Code","employee_code":"000123","branch_id":"34cccccc-cccc-cccc-cccc-ccccccccccc1"}]'::jsonb
) AS body;
SELECT is(
  (public.commit_import(
    '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    '[{"name":"Zero Code","employee_code":"000123","branch_id":"34cccccc-cccc-cccc-cccc-ccccccccccc1"}]'::jsonb,
    (SELECT body->>'preview_key' FROM t06_ok)
  )->>'ok')::boolean,
  true,
  'T06 default branch commit imports a valid batch'
);
RESET ROLE;
SELECT is(
  (SELECT employee_code FROM public.employees WHERE company_id = '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1' AND name = 'Zero Code'),
  '000123',
  'T06 import preserves a textual employee code with leading zeros'
);
SELECT is(
  (SELECT count(*)::int FROM public.assignments a
     JOIN public.employees e ON e.company_id = a.company_id AND e.id = a.employee_id
    WHERE e.company_id = '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1' AND e.employee_code = '000123'
      AND a.branch_id = '34cccccc-cccc-cccc-cccc-ccccccccccc1'),
  1,
  'T06 imported employee receives exactly one branch assignment'
);

INSERT INTO public.employees (company_id, id, employee_code, name)
SELECT
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  gen_random_uuid(),
  lpad((881000 + g)::text, 6, '0'),
  'Cap ' || g
FROM generate_series(1, 94) AS g;

SET LOCAL ROLE authenticated;
CREATE TEMP TABLE t06_cap AS
SELECT public.preview_import(
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '[{"name":"Over Cap","employee_code":"881200","branch_id":"34cccccc-cccc-cccc-cccc-ccccccccccc1"}]'::jsonb
) AS body;
SELECT ok(
  (SELECT body->'errors' @> '[{"row":0,"error":"active_employee_cap"}]'::jsonb FROM t06_cap),
  'T06 preview rejects a batch that would exceed 100 active employees'
);
SELECT is(
  (public.commit_import(
    '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    '[{"name":"Over Cap","employee_code":"881200","branch_id":"34cccccc-cccc-cccc-cccc-ccccccccccc1"}]'::jsonb,
    (SELECT body->>'preview_key' FROM t06_cap)
  )->>'ok')::boolean,
  false,
  'T06 commit refuses a capacity failure'
);
RESET ROLE;
SELECT is(
  (SELECT count(*)::int FROM public.employees WHERE company_id = '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1' AND archived_at IS NULL),
  100,
  'T06 capacity failure inserts no extra employee'
);
DELETE FROM public.assignments
WHERE company_id = '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
  AND employee_id IN (
    SELECT id FROM public.employees
    WHERE company_id = '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
      AND employee_code = '000123'
  );
DELETE FROM public.employee_secrets
WHERE company_id = '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
  AND employee_id IN (
    SELECT id FROM public.employees
    WHERE company_id = '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
      AND employee_code = '000123'
  );
DELETE FROM public.employees
WHERE company_id = '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
  AND (employee_code BETWEEN '881001' AND '881094' OR employee_code = '000123');

CREATE TEMP TABLE t07_shift AS
SELECT (private.ensure_shift('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd2', now())).id AS shift_id;

INSERT INTO public.punches (
  company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
) VALUES (
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd2',
  '34cccccc-cccc-cccc-cccc-ccccccccccc1', '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee2',
  (SELECT shift_id FROM t07_shift),
  'IN', now() - interval '20 minutes', 'manual', '34aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'open before transfer'
);
SELECT private.rebuild_shift('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', (SELECT shift_id FROM t07_shift));

SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.change_assignment(
      '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '34dddddd-dddd-dddd-dddd-ddddddddddd2',
      '34cccccc-cccc-cccc-cccc-ccccccccccc2',
      CURRENT_DATE,
      NULL,
      'transfer'
    )$$,
  'T07 transfer can be scheduled while attendance is open'
);
RESET ROLE;
SELECT lives_ok($$SELECT private.apply_due_transfers('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1')$$, 'T07 due transfer evaluation runs');
SELECT is(
  (SELECT state FROM public.transfers WHERE employee_id = '34dddddd-dddd-dddd-dddd-ddddddddddd2'),
  'blocked',
  'T07 open attendance blocks the transfer'
);
SELECT is(
  (SELECT count(*)::int FROM public.alerts WHERE company_id = '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1' AND kind = 'transfer_blocked' AND resolved_at IS NULL),
  1,
  'T07 blocked transfer raises one alert'
);

INSERT INTO public.punches (
  company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
) VALUES (
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd2',
  '34cccccc-cccc-cccc-cccc-ccccccccccc1', '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee2',
  (SELECT shift_id FROM t07_shift),
  'OUT', now() - interval '10 minutes', 'manual', '34aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'settle before transfer'
);
SELECT private.rebuild_shift('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', (SELECT shift_id FROM t07_shift));
SELECT lives_ok($$SELECT private.apply_due_transfers('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1')$$, 'T07 transfer applies after settlement');
SELECT is(
  (SELECT state FROM public.transfers WHERE employee_id = '34dddddd-dddd-dddd-dddd-ddddddddddd2'),
  'applied',
  'T07 settled attendance allows the transfer'
);
SELECT is(
  (SELECT employee_code FROM public.employees WHERE id = '34dddddd-dddd-dddd-dddd-ddddddddddd2'),
  '880002',
  'T07 employee code stays the same after transfer'
);
SELECT is(
  (SELECT count(*)::int FROM public.punches WHERE employee_id = '34dddddd-dddd-dddd-dddd-ddddddddddd2' AND branch_id = '34cccccc-cccc-cccc-cccc-ccccccccccc1'),
  2,
  'T07 historical punches keep the original branch'
);

UPDATE public.assignments
SET active_dates = daterange('2026-01-01', '2026-03-01', '[)')
WHERE id = '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee5';
UPDATE public.employees SET archived_at = '2026-03-01' WHERE id = '34dddddd-dddd-dddd-dddd-ddddddddddd5';
SET LOCAL ROLE authenticated;
SELECT is(
  (public.change_assignment(
    '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    '34dddddd-dddd-dddd-dddd-ddddddddddd5',
    '34cccccc-cccc-cccc-cccc-ccccccccccc1',
    '2026-03-10',
    NULL,
    'rehire'
  )->>'kind'),
  'rehire',
  'T08 rehire uses the same employee identity'
);
RESET ROLE;
SELECT is(
  (SELECT archived_at FROM public.employees WHERE id = '34dddddd-dddd-dddd-dddd-ddddddddddd5'),
  NULL,
  'T08 rehire restores the archived employee'
);
SELECT throws_ok(
  $$SELECT private.ensure_shift('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd5', private.cairo_ts('2026-03-05', '12:00'))$$,
  'P0001',
  'no_assignment',
  'T08 gap day has no assignment and is not treated as a work absence'
);
SELECT is(
  (SELECT count(*)::int FROM public.operational_days WHERE employee_id = '34dddddd-dddd-dddd-dddd-ddddddddddd5' AND workday = '2026-03-05' AND status = 'absent'),
  0,
  'T08 gap day does not create an absence row'
);

SET LOCAL ROLE authenticated;
CREATE TEMP TABLE t09_first AS
SELECT public.rotate_qr('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34cccccc-cccc-cccc-cccc-ccccccccccc1') AS body;
CREATE TEMP TABLE t09_second AS
SELECT public.rotate_qr('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34cccccc-cccc-cccc-cccc-ccccccccccc1') AS body;
RESET ROLE;
SELECT is(
  (SELECT count(*)::int FROM public.branch_tokens WHERE branch_id = '34cccccc-cccc-cccc-cccc-ccccccccccc1' AND revoked_at IS NULL),
  1,
  'T09 only one branch QR remains active after rotation'
);
SELECT ok(
  (SELECT token_digest = private.token_digest((SELECT body->>'token' FROM t09_second))
     FROM public.branch_tokens WHERE branch_id = '34cccccc-cccc-cccc-cccc-ccccccccccc1' AND revoked_at IS NULL),
  'T09 the replacement token is the active digest'
);

UPDATE public.sessions
SET validity = tstzrange(now() - interval '3 hours', now() - interval '1 hour', '[)')
WHERE id = '34ffffff-ffff-ffff-ffff-fffffffffff1';
SELECT is(
  public.employee_prepare_punch('34000000-0000-0000-0000-000000000010', '880003', '123456', 'IN')->>'error',
  'in_not_allowed',
  'T10 expired session blocks a new IN'
);

INSERT INTO public.punches (
  company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
) VALUES (
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd3',
  '34cccccc-cccc-cccc-cccc-ccccccccccc1', '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee3',
  (private.ensure_shift('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd3', now() - interval '20 minutes')).id,
  'IN', now() - interval '20 minutes', 'manual', '34aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'open before expiry'
);
SELECT private.rebuild_shift(
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  (SELECT shift_id FROM public.punches WHERE employee_id = '34dddddd-dddd-dddd-dddd-ddddddddddd3' AND action = 'IN')
);
SELECT ok(
  (public.employee_prepare_punch('34000000-0000-0000-0000-000000000011', '880003', '123456', 'OUT')->>'ok')::boolean,
  'T10 expired session still allows completing an eligible open OUT'
);

UPDATE public.sessions
SET validity = tstzrange(now() - interval '1 hour', now() + interval '12 hours', '[)'),
    state = 'stopped',
    stopped_at = now()
WHERE id = '34ffffff-ffff-ffff-ffff-fffffffffff1';
SELECT is(
  public.employee_prepare_punch('34000000-0000-0000-0000-000000000012', '880003', '123456', 'OUT')->>'error',
  'session_stopped',
  'T11 manual stop blocks OUT even with open attendance'
);

UPDATE public.sessions SET state = 'active', stopped_at = NULL WHERE id = '34ffffff-ffff-ffff-ffff-fffffffffff1';

INSERT INTO public.schedule_versions (company_id, branch_id, active_dates, week_pattern, timezone) VALUES
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-03-02', '2026-03-03', '[)'),
 '{"1":{"start":"10:00","end":"18:00"}}'::jsonb, 'Africa/Cairo');
INSERT INTO public.schedule_versions (company_id, employee_id, active_dates, week_pattern, timezone) VALUES
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd4', daterange('2026-03-02', '2026-03-03', '[)'),
 '{"1":{"start":"11:00","end":"19:00"}}'::jsonb, 'Africa/Cairo');
INSERT INTO public.exceptions (company_id, employee_id, workday, kind, shift_override, reason) VALUES
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd4', '2026-03-02', 'shift', '{"start":"08:00","end":"16:00"}', 'day override');

SELECT is(
  (private.ensure_shift('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd4', private.cairo_ts('2026-03-02', '12:00'))).starts_at,
  private.cairo_ts('2026-03-02', '08:00'),
  'T17 day exception outranks employee, branch and company schedules'
);

INSERT INTO public.exceptions (company_id, employee_id, workday, kind, reason)
SELECT '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd4', d::date, 'leave', 'week leave'
FROM generate_series('2026-03-02'::date, '2026-03-08'::date, interval '1 day') AS d;
INSERT INTO public.exceptions (company_id, workday, kind, reason) VALUES
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '2026-03-04', 'holiday', 'company holiday');

SELECT is(
  (SELECT count(*)::int
     FROM generate_series('2026-03-02'::date, '2026-03-08'::date, interval '1 day') AS d
     CROSS JOIN LATERAL private.classify_day(
       '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
       '34dddddd-dddd-dddd-dddd-ddddddddddd4',
       '34cccccc-cccc-cccc-cccc-ccccccccccc1',
       d::date,
       (SELECT week_pattern FROM public.schedule_versions WHERE company_id = '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1' AND branch_id IS NULL AND employee_id IS NULL)
     ) AS cls
    WHERE cls.day_kind = 'leave'),
  4,
  'T18 four personal leave days remain after holiday and rest priority'
);
SELECT is(
  (SELECT count(*)::int
     FROM generate_series('2026-03-02'::date, '2026-03-08'::date, interval '1 day') AS d
     CROSS JOIN LATERAL private.classify_day(
       '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
       '34dddddd-dddd-dddd-dddd-ddddddddddd4',
       '34cccccc-cccc-cccc-cccc-ccccccccccc1',
       d::date,
       (SELECT week_pattern FROM public.schedule_versions WHERE company_id = '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1' AND branch_id IS NULL AND employee_id IS NULL)
     ) AS cls
    WHERE cls.day_kind = 'holiday'),
  1,
  'T18 the holiday is classified once'
);
SELECT is(
  (SELECT count(*)::int
     FROM generate_series('2026-03-02'::date, '2026-03-08'::date, interval '1 day') AS d
     CROSS JOIN LATERAL private.classify_day(
       '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
       '34dddddd-dddd-dddd-dddd-ddddddddddd4',
       '34cccccc-cccc-cccc-cccc-ccccccccccc1',
       d::date,
       (SELECT week_pattern FROM public.schedule_versions WHERE company_id = '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1' AND branch_id IS NULL AND employee_id IS NULL)
     ) AS cls
    WHERE cls.day_kind = 'rest'),
  2,
  'T18 the two rest days stay rest'
);

CREATE TEMP TABLE t21_shift AS
SELECT (private.ensure_shift('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd1', private.cairo_ts('2026-03-03', '09:00'))).id AS shift_id;
INSERT INTO public.punches (
  company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
) VALUES
(
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd1',
  '34cccccc-cccc-cccc-cccc-ccccccccccc1', '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee1',
  (SELECT shift_id FROM t21_shift), 'IN', private.cairo_ts('2026-03-03', '09:00'),
  'manual', '34aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 't21 in'
),
(
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd1',
  '34cccccc-cccc-cccc-cccc-ccccccccccc1', '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee1',
  (SELECT shift_id FROM t21_shift), 'OUT', private.cairo_ts('2026-03-03', '09:00') + interval '24 hours',
  'manual', '34aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 't21 out'
);
SELECT private.rebuild_shift('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', (SELECT shift_id FROM t21_shift));
SELECT is(
  (SELECT count(*)::int FROM public.intervals WHERE shift_id = (SELECT shift_id FROM t21_shift) AND state = 'complete'),
  0,
  'T21 an OUT at exactly 24 hours is not auto-linked'
);

INSERT INTO public.employees (company_id, id, employee_code, name) VALUES
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd7', '880006', 'Next Emp');
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason) VALUES
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee7', '34dddddd-dddd-dddd-dddd-ddddddddddd7', '34cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-01-01', NULL, '[)'), 'hire');

CREATE TEMP TABLE t21_next AS
SELECT (private.ensure_shift('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd7', private.cairo_ts('2026-03-04', '16:00'))).id AS shift_id;
SELECT private.ensure_shift('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd7', private.cairo_ts('2026-03-05', '09:00'));
INSERT INTO public.punches (
  company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
) VALUES
(
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd7',
  '34cccccc-cccc-cccc-cccc-ccccccccccc1', '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee7',
  (SELECT shift_id FROM t21_next), 'IN', private.cairo_ts('2026-03-04', '16:00'),
  'manual', '34aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 't21 next in'
),
(
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd7',
  '34cccccc-cccc-cccc-cccc-ccccccccccc1', '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee7',
  (SELECT shift_id FROM t21_next), 'OUT', private.cairo_ts('2026-03-05', '09:00'),
  'manual', '34aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 't21 next out'
);
SELECT private.rebuild_shift('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', (SELECT shift_id FROM t21_next));
SELECT is(
  (SELECT count(*)::int FROM public.intervals WHERE shift_id = (SELECT shift_id FROM t21_next) AND state = 'complete'),
  0,
  'T21 an OUT at the next shift start is not auto-linked'
);
SELECT is(
  (SELECT count(*)::int FROM public.reviews WHERE shift_id = (SELECT shift_id FROM t21_next) AND kind = 'missing_out' AND status = 'open'),
  1,
  'T21 next-shift cutoff opens a missing-out review'
);
SELECT is(
  (SELECT coalesce((SELECT recorded FROM public.operational_days WHERE shift_id = (SELECT shift_id FROM t21_next)), 0)),
  0::bigint,
  'T21 next-shift cutoff does not invent recorded hours'
);

CREATE TEMP TABLE t22_shift AS
SELECT (private.ensure_shift('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd4', private.cairo_ts('2026-03-09', '09:00'))).id AS shift_id;
INSERT INTO public.punches (
  company_id, id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
) VALUES
(
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34000000-0000-0000-0000-000000000041',
  '34dddddd-dddd-dddd-dddd-ddddddddddd4', '34cccccc-cccc-cccc-cccc-ccccccccccc1',
  '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee4', (SELECT shift_id FROM t22_shift),
  'IN', private.cairo_ts('2026-03-09', '09:00'), 'manual', '34aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'first in'
),
(
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34000000-0000-0000-0000-000000000042',
  '34dddddd-dddd-dddd-dddd-ddddddddddd4', '34cccccc-cccc-cccc-cccc-ccccccccccc1',
  '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee4', (SELECT shift_id FROM t22_shift),
  'IN', private.cairo_ts('2026-03-09', '09:10'), 'manual', '34aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'second in'
),
(
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34000000-0000-0000-0000-000000000043',
  '34dddddd-dddd-dddd-dddd-ddddddddddd4', '34cccccc-cccc-cccc-cccc-ccccccccccc1',
  '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee4', (SELECT shift_id FROM t22_shift),
  'OUT', private.cairo_ts('2026-03-09', '17:00'), 'manual', '34aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'out'
);
SELECT private.rebuild_shift('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', (SELECT shift_id FROM t22_shift));
SELECT is(
  (SELECT state FROM public.intervals WHERE entry_id = '34000000-0000-0000-0000-000000000041'),
  'missing_out',
  'T22 the first unmatched IN stays incomplete'
);
SELECT is(
  (SELECT entry_id FROM public.intervals WHERE exit_id = '34000000-0000-0000-0000-000000000043'),
  '34000000-0000-0000-0000-000000000042'::uuid,
  'T22 the OUT pairs with the latest IN'
);

SELECT is(
  (private.compute_metrics(
    private.cairo_ts('2026-03-02', '09:00'),
    private.cairo_ts('2026-03-02', '17:00'),
    ARRAY[]::tstzrange[],
    'exempt', true, NULL
  )->>'shortfall')::bigint,
  0::bigint,
  'T25 full exemption has no shortfall'
);
SELECT is(
  (private.compute_metrics(
    private.cairo_ts('2026-03-02', '09:00'),
    private.cairo_ts('2026-03-02', '17:00'),
    ARRAY[]::tstzrange[],
    'mission', true, NULL
  )->>'status'),
  'mission',
  'T25 a mission without punches covers the shift without invented attendance'
);

INSERT INTO public.exceptions (company_id, employee_id, workday, kind, reason) VALUES
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd1', '2026-03-06', 'rest', 'rest day');
SET LOCAL ROLE authenticated;
SELECT throws_ok(
  $$SELECT public.save_exception(
      '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_id":"34dddddd-dddd-dddd-dddd-ddddddddddd1","workday":"2026-03-06","kind":"mission","reason":"conflict"}'::jsonb
    )$$,
  'P0001',
  'mission_conflict',
  'T25 a mission that conflicts with rest is rejected before save'
);

RESET ROLE;
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason) VALUES
('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '34eeeeee-eeee-eeee-eeee-eeeeeeeeeee6', '34dddddd-dddd-dddd-dddd-ddddddddddd6', '34cccccc-cccc-cccc-cccc-ccccccccccc3', daterange('2026-01-01', NULL, '[)'), 'hire');

CREATE TEMP TABLE t27_shift AS
SELECT (private.ensure_shift(
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2',
  '34dddddd-dddd-dddd-dddd-ddddddddddd6',
  private.cairo_ts('2026-03-09', '12:00')
)).*;

SELECT is(
  (SELECT day_kind FROM t27_shift),
  'missing_schedule',
  'T27 a missing schedule opens a review day instead of a work shift'
);
SELECT is(
  (SELECT count(*)::int FROM public.reviews WHERE shift_id = (SELECT id FROM t27_shift) AND kind = 'missing_schedule' AND status = 'open'),
  1,
  'T27 a missing schedule opens one review'
);
SELECT private.rebuild_shift('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', (SELECT id FROM t27_shift));
SELECT is(
  (SELECT status FROM public.operational_days WHERE shift_id = (SELECT id FROM t27_shift)),
  'review',
  'T27 missing schedule stays under review'
);
SELECT ok(
  (SELECT status IS DISTINCT FROM 'absent' FROM public.operational_days WHERE shift_id = (SELECT id FROM t27_shift)),
  'T27 missing schedule does not assume absence'
);

CREATE TEMP TABLE t32_run AS
SELECT public.refresh_report(
  '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  'summary',
  '{}'::jsonb,
  '34000000-0000-0000-0000-000000000099'
) AS body;
SELECT ok((SELECT (body->>'ok')::boolean FROM t32_run), 'T32 manual refresh creates a stored report');
SELECT ok(
  (SELECT public.export_csv(
      '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      (body->>'run_id')::uuid,
      '{}'::jsonb
    ) LIKE E'\uFEFF%' FROM t32_run),
  'T32 CSV export starts with a UTF-8 BOM for Arabic clients'
);
SELECT throws_ok(
  $$SELECT public.export_csv(
      '34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      (SELECT (body->>'run_id')::uuid FROM t32_run),
      '{"branch_id":"34cccccc-cccc-cccc-cccc-ccccccccccc1"}'::jsonb
    )$$,
  'P0001',
  'report_mismatch',
  'T32 export refuses filters that do not match the stored run'
);

RESET ROLE;
SET LOCAL ROLE anon;
SELECT throws_ok(
  $$SELECT public.reset_pin('34bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '34dddddd-dddd-dddd-dddd-ddddddddddd1')$$,
  '42501',
  NULL,
  'unauthenticated callers cannot reset a PIN'
);

SELECT * FROM finish();
ROLLBACK;
