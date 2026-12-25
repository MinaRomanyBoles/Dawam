BEGIN;
SELECT plan(23);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  '21aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'authenticated', 'authenticated', 'recheck-ops@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'Recheck Ops');
INSERT INTO public.branches (company_id, id, name)
VALUES ('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21cccccc-cccc-cccc-cccc-ccccccccccc1', 'HQ');
INSERT INTO public.employees (company_id, id, employee_code, name) VALUES
('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21dddddd-dddd-dddd-dddd-ddddddddddd1', '886001', 'Gap Emp'),
('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21dddddd-dddd-dddd-dddd-ddddddddddd2', '886002', 'No Schedule'),
('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21dddddd-dddd-dddd-dddd-ddddddddddd3', '886003', 'Leave Emp'),
('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21dddddd-dddd-dddd-dddd-ddddddddddd4', '886004', 'Punch Emp'),
('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21dddddd-dddd-dddd-dddd-ddddddddddd5', '886005', 'Rest Emp');
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason) VALUES
('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21eeeeee-eeee-eeee-eeee-eeeeeeeeeee1', '21dddddd-dddd-dddd-dddd-ddddddddddd1', '21cccccc-cccc-cccc-cccc-ccccccccccc1', daterange(private.cairo_date(now()) - 3, private.cairo_date(now()) + 1, '[)'), 'hire'),
('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', '21dddddd-dddd-dddd-dddd-ddddddddddd2', '21cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-03-02', '2026-03-03', '[)'), 'hire'),
('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21eeeeee-eeee-eeee-eeee-eeeeeeeeeee3', '21dddddd-dddd-dddd-dddd-ddddddddddd3', '21cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-03-02', '2026-03-03', '[)'), 'hire'),
('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21eeeeee-eeee-eeee-eeee-eeeeeeeeeee4', '21dddddd-dddd-dddd-dddd-ddddddddddd4', '21cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-03-02', '2026-03-03', '[)'), 'hire'),
('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21eeeeee-eeee-eeee-eeee-eeeeeeeeeee5', '21dddddd-dddd-dddd-dddd-ddddddddddd5', '21cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-03-02', '2026-03-03', '[)'), 'hire');
INSERT INTO public.schedule_versions (company_id, employee_id, active_dates, week_pattern, timezone) VALUES
('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21dddddd-dddd-dddd-dddd-ddddddddddd1', daterange('2026-01-01', NULL, '[)'), '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb, 'Africa/Cairo'),
('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21dddddd-dddd-dddd-dddd-ddddddddddd3', daterange('2026-01-01', NULL, '[)'), '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb, 'Africa/Cairo'),
('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21dddddd-dddd-dddd-dddd-ddddddddddd4', daterange('2026-01-01', NULL, '[)'), '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb, 'Africa/Cairo'),
('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21dddddd-dddd-dddd-dddd-ddddddddddd5', daterange('2026-01-01', NULL, '[)'), '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb, 'Africa/Cairo');
INSERT INTO public.exceptions (company_id, employee_id, workday, kind, reason)
VALUES ('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21dddddd-dddd-dddd-dddd-ddddddddddd3', '2026-03-02', 'leave', 'leave');

SELECT private.materialize_due_day(
  '21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '21dddddd-dddd-dddd-dddd-ddddddddddd1',
  private.cairo_date(now()) - 1
);
CREATE TEMP TABLE gap_snap AS
SELECT workday, source_version, computed_at
FROM public.operational_days
WHERE employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd1';

SELECT private.recover_due_work('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1');
SELECT is(
  (SELECT count(*)::int FROM public.operational_days WHERE employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd1' AND workday < private.cairo_date(now())),
  3,
  'T31 a three-day outage recovers every due day without punches'
);
SELECT is(
  (SELECT source_version FROM public.operational_days WHERE employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd1' AND workday = private.cairo_date(now()) - 1),
  (SELECT source_version FROM gap_snap WHERE workday = private.cairo_date(now()) - 1),
  'T31 recovery does not bump a healthy completed day'
);

CREATE TEMP TABLE report_before AS
SELECT count(*)::int AS n FROM public.report_runs WHERE company_id = '21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1';
SELECT set_config('request.jwt.claims', '{"sub":"21aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '21aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', true);
SET LOCAL ROLE authenticated;
SELECT public.read_dashboard('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1');
SELECT public.read_dashboard('21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1');
RESET ROLE;
SELECT is(
  (SELECT source_version FROM public.operational_days WHERE employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd1' AND workday = private.cairo_date(now()) - 1),
  (SELECT source_version FROM gap_snap WHERE workday = private.cairo_date(now()) - 1),
  'T31 reading the dashboard twice keeps the healthy day version'
);
SELECT is(
  (SELECT count(*)::int FROM public.report_runs WHERE company_id = '21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'),
  (SELECT n FROM report_before),
  'T31 dashboard recovery does not create a report'
);

SELECT is(
  (SELECT status FROM public.operational_days WHERE employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd2' AND workday = '2026-03-02'),
  'review',
  'T27 a missing schedule without punches stays under review'
);
SELECT is(
  (SELECT count(*)::int FROM public.reviews r JOIN public.shift_instances s ON s.id = r.shift_id WHERE s.employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd2' AND r.kind = 'missing_schedule' AND r.status = 'open'),
  1,
  'T27 recovery opens one missing-schedule review without punches'
);
SELECT isnt(
  (SELECT status FROM public.operational_days WHERE employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd2' AND workday = '2026-03-02'),
  'absent',
  'T27 a missing schedule is not converted into absence'
);
SELECT is(
  (SELECT status FROM public.operational_days WHERE employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd3' AND workday = '2026-03-02'),
  'leave',
  'T25 leave without punches stays leave'
);

CREATE TEMP TABLE hol AS
SELECT (private.cairo_date(now()) - 2)::text AS company_day,
       (private.cairo_date(now()) - 3)::text AS branch_day;
GRANT SELECT ON hol TO authenticated;

SELECT set_config('request.jwt.claims', '{"sub":"21aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '21aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(
  format(
    $$SELECT public.save_exception(
        '21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
        '{"kind":"holiday","workday":"%s","reason":"company holiday"}'::jsonb
      )$$,
    (SELECT company_day FROM hol)
  ),
  'T25 a company holiday can be saved after recover already created the day'
);
SELECT lives_ok(
  format(
    $$SELECT public.save_exception(
        '21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
        '{"kind":"holiday","branch_id":"21cccccc-cccc-cccc-cccc-ccccccccccc1","workday":"%s","reason":"branch holiday"}'::jsonb
      )$$,
    (SELECT branch_day FROM hol)
  ),
  'T25 a branch holiday can be saved after recover already created the day'
);
RESET ROLE;
SELECT is(
  (SELECT status FROM public.operational_days WHERE employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd1' AND workday = private.cairo_date(now()) - 2),
  'holiday',
  'T25 a company holiday without punches stays holiday'
);
SELECT is(
  (SELECT status FROM public.operational_days WHERE employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd1' AND workday = private.cairo_date(now()) - 3),
  'holiday',
  'T25 a branch holiday without punches stays holiday'
);
SELECT private.materialize_due_day(
  '21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '21dddddd-dddd-dddd-dddd-ddddddddddd5',
  '2026-03-02'
);
SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.save_exception(
      '21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_id":"21dddddd-dddd-dddd-dddd-ddddddddddd5","kind":"rest","workday":"2026-03-02","reason":"rest day"}'::jsonb
    )$$,
  'T25 a rest exception can be saved after the shift exists'
);
RESET ROLE;
SELECT is(
  (SELECT status FROM public.operational_days WHERE employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd5' AND workday = '2026-03-02'),
  'rest',
  'T25 a rest exception without punches stays rest'
);
SELECT isnt(
  (SELECT status FROM public.operational_days WHERE employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd5' AND workday = '2026-03-02'),
  'absent',
  'T25 rest is not converted into absence'
);

SELECT private.ensure_shift(
  '21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '21dddddd-dddd-dddd-dddd-ddddddddddd4',
  private.cairo_ts('2026-03-02', '12:00')
);
INSERT INTO public.punches (company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason)
SELECT '21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21dddddd-dddd-dddd-dddd-ddddddddddd4', '21cccccc-cccc-cccc-cccc-ccccccccccc1',
       '21eeeeee-eeee-eeee-eeee-eeeeeeeeeee4', s.id, 'IN', private.cairo_ts('2026-03-02', '09:00'), 'manual',
       '21aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'in'
FROM public.shift_instances s
WHERE s.employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd4' AND s.workday = '2026-03-02';
SELECT private.rebuild_shift(
  '21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  (SELECT id FROM public.shift_instances WHERE employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd4' AND workday = '2026-03-02')
);

CREATE TEMP TABLE miss AS
SELECT r.id AS review_id, s.id AS shift_id, od.source_version,
       private.cairo_ts('2026-03-02', '17:00') AS out_at,
       private.cairo_ts('2026-03-02', '17:05') AS other_at,
       private.cairo_ts('2026-03-02', '17:10') AS conflict_at
FROM public.reviews r
JOIN public.shift_instances s ON s.id = r.shift_id
JOIN public.operational_days od ON od.shift_id = s.id
WHERE s.employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd4' AND r.kind = 'missing_out' AND r.status = 'open';
GRANT SELECT ON miss TO authenticated;

SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.manual_punch(
      '21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'::uuid,
      '21dddddd-dddd-dddd-dddd-ddddddddddd4'::uuid,
      'OUT',
      (SELECT out_at FROM miss),
      'add missing out',
      (SELECT shift_id FROM miss),
      (SELECT review_id FROM miss),
      '21000000-0000-0000-0000-000000000001'::uuid,
      (SELECT source_version FROM miss)::integer
    )$$,
  'T26 the first missing OUT add succeeds'
);
SELECT throws_ok(
  $$SELECT public.manual_punch(
      '21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'::uuid,
      '21dddddd-dddd-dddd-dddd-ddddddddddd4'::uuid,
      'OUT',
      (SELECT other_at FROM miss),
      'second add',
      (SELECT shift_id FROM miss),
      (SELECT review_id FROM miss),
      '21000000-0000-0000-0000-000000000002'::uuid,
      (SELECT source_version FROM miss)::integer
    )$$,
  'P0001',
  'version_conflict',
  'T26 a concurrent missing add with the old preview is rejected'
);
SELECT is(
  (public.manual_punch(
      '21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'::uuid,
      '21dddddd-dddd-dddd-dddd-ddddddddddd4'::uuid,
      'OUT',
      (SELECT out_at FROM miss),
      'add missing out',
      (SELECT shift_id FROM miss),
      (SELECT review_id FROM miss),
      '21000000-0000-0000-0000-000000000001'::uuid,
      (SELECT source_version FROM miss)::integer
    )->>'replay')::boolean,
  true,
  'T26 a matching retry returns the original receipt'
);
SELECT throws_ok(
  $$SELECT public.manual_punch(
      '21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'::uuid,
      '21dddddd-dddd-dddd-dddd-ddddddddddd4'::uuid,
      'OUT',
      (SELECT conflict_at FROM miss),
      'add missing out',
      (SELECT shift_id FROM miss),
      (SELECT review_id FROM miss),
      '21000000-0000-0000-0000-000000000001'::uuid,
      (SELECT source_version FROM miss)::integer
    )$$,
  'P0001',
  'request_conflict',
  'T26 the same request id with different content is rejected'
);
RESET ROLE;
SELECT is(
  (SELECT count(*)::int FROM public.punches WHERE employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd4' AND action = 'OUT'),
  1,
  'T26 concurrent missing add writes one OUT'
);

CREATE TEMP TABLE clocks AS
SELECT private.cairo_ts('2026-03-02', '09:15') AS corrected_in;
GRANT SELECT ON clocks TO authenticated;
INSERT INTO public.punch_revisions (company_id, punch_id, revision, effective_action, occurred_at, shift_id, voided, reason, actor_id)
SELECT p.company_id, p.id, 1, p.action, (SELECT corrected_in FROM clocks), p.shift_id, false, 'corrected', '21aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1'
FROM public.punches p
WHERE p.employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd4' AND p.action = 'IN';
INSERT INTO public.punches (company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason)
SELECT '21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '21dddddd-dddd-dddd-dddd-ddddddddddd4', '21cccccc-cccc-cccc-cccc-ccccccccccc1',
       '21eeeeee-eeee-eeee-eeee-eeeeeeeeeee4', s.id, 'IN', private.cairo_ts('2026-03-02', '08:00'), 'manual',
       '21aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'void me'
FROM public.shift_instances s
WHERE s.employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd4' AND s.workday = '2026-03-02';
INSERT INTO public.punch_revisions (company_id, punch_id, revision, effective_action, occurred_at, shift_id, voided, reason, actor_id)
SELECT p.company_id, p.id, 1, p.action, p.occurred_at, p.shift_id, true, 'voided', '21aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1'
FROM public.punches p
WHERE p.employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd4' AND p.reason = 'void me';

SET LOCAL ROLE authenticated;
CREATE TEMP TABLE move_run AS
SELECT public.refresh_report(
  '21bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  'movements',
  '{"employee_id":"21dddddd-dddd-dddd-dddd-ddddddddddd4"}'::jsonb,
  '21000000-0000-0000-0000-000000000028'
) AS body;
SELECT is(
  (SELECT count(*)::int FROM public.report_rows WHERE run_id = ((SELECT body FROM move_run)->>'run_id')::uuid),
  2,
  'T28 the movement report keeps the corrected pair and drops the voided punch'
);
SELECT is(
  (SELECT (payload->>'occurred_at')::timestamptz FROM public.report_rows WHERE run_id = ((SELECT body FROM move_run)->>'run_id')::uuid AND payload->>'action' = 'IN'),
  (SELECT corrected_in FROM clocks),
  'T28 the movement report uses the effective corrected time'
);
SELECT ok(
  EXISTS (
    SELECT 1 FROM public.punches WHERE employee_id = '21dddddd-dddd-dddd-dddd-ddddddddddd4' AND reason = 'void me'
  ),
  'T28 the original voided punch remains stored for audit'
);
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
