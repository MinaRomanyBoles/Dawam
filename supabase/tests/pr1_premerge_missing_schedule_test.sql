BEGIN;
SELECT plan(16);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'authenticated', 'authenticated', 'premerge-missing@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'Missing Schedule Close');
INSERT INTO public.branches (company_id, id, name)
VALUES ('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '26cccccc-cccc-cccc-cccc-ccccccccccc1', 'HQ');
INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES ('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '26dddddd-dddd-dddd-dddd-ddddddddddd1', '260001', 'No Sched');
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES ('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '26eeeeee-eeee-eeee-eeee-eeeeeeeeeee1', '26dddddd-dddd-dddd-dddd-ddddddddddd1', '26cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-03-02', '2026-03-03', '[)'), 'hire');

SELECT set_config('request.jwt.claims', '{"sub":"26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', true);
SET LOCAL ROLE authenticated;

SELECT ok(
  (public.check_close('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '26cccccc-cccc-cccc-cccc-ccccccccccc1', '2026-03-01')->>'ok')::boolean IS NOT TRUE,
  'missing schedule is inspected before recovery and does not pass close'
);
SELECT ok(
  EXISTS (
    SELECT 1
    FROM jsonb_array_elements(public.check_close('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '26cccccc-cccc-cccc-cccc-ccccccccccc1', '2026-03-01')->'blockers') AS b
    WHERE b->>'reason' = 'missing_schedule'
  ),
  'close blockers name the missing schedule before recovery'
);

RESET ROLE;
SELECT private.recover_due_work('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1');

SELECT is(
  (SELECT count(*)::int FROM public.shift_instances WHERE employee_id = '26dddddd-dddd-dddd-dddd-ddddddddddd1' AND workday = '2026-03-02' AND day_kind = 'missing_schedule'),
  1,
  'recovery materializes the missing-schedule day without inventing a work shift'
);
SELECT is(
  (SELECT count(*)::int FROM public.reviews r JOIN public.shift_instances s ON s.id = r.shift_id WHERE s.employee_id = '26dddddd-dddd-dddd-dddd-ddddddddddd1' AND r.kind = 'missing_schedule' AND r.status = 'open'),
  1,
  'recovery opens one missing_schedule review'
);
SELECT is(
  (SELECT count(*)::int FROM public.punches WHERE employee_id = '26dddddd-dddd-dddd-dddd-ddddddddddd1'),
  0,
  'recovery does not invent attendance for a missing schedule'
);

SET LOCAL ROLE authenticated;
SELECT ok(
  (public.check_close('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '26cccccc-cccc-cccc-cccc-ccccccccccc1', '2026-03-01')->>'ok')::boolean IS NOT TRUE,
  'open missing_schedule review still blocks close after recovery'
);

SELECT lives_ok(
  $$SELECT public.save_schedule(
      '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_id":"26dddddd-dddd-dddd-dddd-ddddddddddd1","start_on":"2026-03-02","week_pattern":{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}}'::jsonb
    )$$,
  'manager can settle the missing schedule from the real schedule command'
);

RESET ROLE;
SELECT is(
  (SELECT day_kind FROM public.shift_instances WHERE employee_id = '26dddddd-dddd-dddd-dddd-ddddddddddd1' AND workday = '2026-03-02'),
  'work',
  'adding the effective schedule reclassifies the former missing-schedule day'
);
SELECT is(
  (SELECT count(*)::int FROM public.reviews r JOIN public.shift_instances s ON s.id = r.shift_id WHERE s.employee_id = '26dddddd-dddd-dddd-dddd-ddddddddddd1' AND r.kind = 'missing_schedule' AND r.status = 'open'),
  0,
  'settled missing_schedule review is closed after the cause is gone'
);
SELECT ok(
  EXISTS (
    SELECT 1 FROM public.audit_events
    WHERE company_id = '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
      AND entity_type IN ('review', 'schedule')
  ),
  'schedule settlement is recorded in the audit trail'
);
SELECT is(
  (SELECT count(*)::int FROM public.punches WHERE employee_id = '26dddddd-dddd-dddd-dddd-ddddddddddd1'),
  0,
  'settling the schedule does not invent attendance'
);

SELECT private.recover_due_work('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1');
SELECT is(
  (SELECT count(*)::int FROM public.reviews r JOIN public.shift_instances s ON s.id = r.shift_id WHERE s.employee_id = '26dddddd-dddd-dddd-dddd-ddddddddddd1' AND r.kind = 'missing_schedule'),
  1,
  'recovery after settlement does not duplicate the missing_schedule review'
);

INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES ('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '26dddddd-dddd-dddd-dddd-ddddddddddd2', '260002', 'Open Out');
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES ('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '26eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', '26dddddd-dddd-dddd-dddd-ddddddddddd2', '26cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-03-02', '2026-03-03', '[)'), 'hire');
INSERT INTO public.schedule_versions (company_id, employee_id, active_dates, week_pattern, timezone)
VALUES (
  '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '26dddddd-dddd-dddd-dddd-ddddddddddd2',
  daterange('2026-03-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
);
SELECT private.ensure_shift(
  '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '26dddddd-dddd-dddd-dddd-ddddddddddd2',
  private.cairo_ts('2026-03-02', '12:00')
);
INSERT INTO public.punches (company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason)
SELECT '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '26dddddd-dddd-dddd-dddd-ddddddddddd2', '26cccccc-cccc-cccc-cccc-ccccccccccc1',
       '26eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', s.id, 'IN', private.cairo_ts('2026-03-02', '09:00'), 'manual',
       '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'in only'
FROM public.shift_instances s
WHERE s.employee_id = '26dddddd-dddd-dddd-dddd-ddddddddddd2' AND s.workday = '2026-03-02';
SELECT private.rebuild_shift(
  '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  (SELECT id FROM public.shift_instances WHERE employee_id = '26dddddd-dddd-dddd-dddd-ddddddddddd2' AND workday = '2026-03-02')
);

SET LOCAL ROLE authenticated;
SELECT ok(
  EXISTS (
    SELECT 1
    FROM jsonb_array_elements(public.check_close('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '26cccccc-cccc-cccc-cccc-ccccccccccc1', '2026-03-01')->'blockers') AS b
    WHERE b->>'reason' IN ('pending_review', 'missing_out', 'open')
  ),
  'a real missing-out review stays visible after the schedule is settled'
);
SELECT is(
  (SELECT count(*)::int FROM public.reviews r JOIN public.shift_instances s ON s.id = r.shift_id WHERE s.employee_id = '26dddddd-dddd-dddd-dddd-ddddddddddd2' AND r.kind = 'missing_out' AND r.status = 'open'),
  1,
  'settling the other employee schedule does not hide a real missing-out review'
);

RESET ROLE;
INSERT INTO public.punches (company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason)
SELECT '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '26dddddd-dddd-dddd-dddd-ddddddddddd2', '26cccccc-cccc-cccc-cccc-ccccccccccc1',
       '26eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', s.id, 'OUT', private.cairo_ts('2026-03-02', '17:00'), 'manual',
       '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'close out'
FROM public.shift_instances s
WHERE s.employee_id = '26dddddd-dddd-dddd-dddd-ddddddddddd2' AND s.workday = '2026-03-02';
SELECT private.rebuild_shift(
  '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  (SELECT id FROM public.shift_instances WHERE employee_id = '26dddddd-dddd-dddd-dddd-ddddddddddd2' AND workday = '2026-03-02')
);
SELECT private.recover_due_work('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1');

SET LOCAL ROLE authenticated;
SELECT ok(
  (public.check_close('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '26cccccc-cccc-cccc-cccc-ccccccccccc1', '2026-03-01')->>'ok')::boolean,
  'branch close is possible after the missing schedule is settled and no other blockers remain'
);
SELECT lives_ok(
  $$SELECT public.close_month(
      '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '26cccccc-cccc-cccc-cccc-ccccccccccc1',
      '2026-03-01',
      (public.check_close('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '26cccccc-cccc-cccc-cccc-ccccccccccc1', '2026-03-01')->>'source_version')::bigint
    )$$,
  'close_month succeeds after the settled missing schedule and completed attendance'
);

SELECT * FROM finish();
ROLLBACK;
