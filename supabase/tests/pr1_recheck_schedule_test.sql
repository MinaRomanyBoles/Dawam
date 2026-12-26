BEGIN;
SELECT plan(10);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  '17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'authenticated', 'authenticated', 'recheck-schedule@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'Schedule Recheck');
INSERT INTO public.branches (company_id, id, name)
VALUES ('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '17cccccc-cccc-cccc-cccc-ccccccccccc1', 'HQ');
INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES ('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '17dddddd-dddd-dddd-dddd-ddddddddddd1', '887001', 'Hist Emp');
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES (
  '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '17eeeeee-eeee-eeee-eeee-eeeeeeeeeee1',
  '17dddddd-dddd-dddd-dddd-ddddddddddd1',
  '17cccccc-cccc-cccc-cccc-ccccccccccc1',
  daterange('2026-03-02', '2026-03-03', '[)'),
  'hire'
);
INSERT INTO public.schedule_versions (company_id, active_dates, week_pattern, timezone)
VALUES (
  '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  daterange('2026-01-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"10:00","end":"14:00"}}'::jsonb,
  'Africa/Cairo'
);

SELECT private.ensure_shift(
  '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '17dddddd-dddd-dddd-dddd-ddddddddddd1',
  private.cairo_ts('2026-03-02', '12:00')
);
INSERT INTO public.punches (company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason)
SELECT '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '17dddddd-dddd-dddd-dddd-ddddddddddd1', '17cccccc-cccc-cccc-cccc-ccccccccccc1',
       '17eeeeee-eeee-eeee-eeee-eeeeeeeeeee1', s.id, punch.action, punch.at, 'manual',
       '17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', punch.reason
FROM public.shift_instances s
CROSS JOIN (
  VALUES
    ('IN', private.cairo_ts('2026-03-02', '09:00'), 'in'),
    ('OUT', private.cairo_ts('2026-03-02', '17:00'), 'out')
) AS punch(action, at, reason)
WHERE s.employee_id = '17dddddd-dddd-dddd-dddd-ddddddddddd1' AND s.workday = '2026-03-02';
SELECT private.rebuild_shift(
  '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  (SELECT id FROM public.shift_instances WHERE employee_id = '17dddddd-dddd-dddd-dddd-ddddddddddd1' AND workday = '2026-03-02')
);

SELECT set_config('request.jwt.claims', '{"sub":"17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '17aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', true);
SET LOCAL ROLE authenticated;

SELECT lives_ok(
  $$SELECT public.save_schedule(
      '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"start_on":"2026-04-01","week_pattern":{"1":{"start":"10:00","end":"18:00"},"2":{"start":"10:00","end":"18:00"},"3":{"start":"10:00","end":"18:00"},"4":{"start":"10:00","end":"18:00"},"5":{"start":"10:00","end":"18:00"},"6":{"start":"10:00","end":"14:00"}}}'::jsonb
    )$$,
  'T17 a later company schedule closes the previous continuous range'
);
SELECT lives_ok(
  $$SELECT public.save_schedule(
      '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"start_on":"2026-05-01","week_pattern":{"1":{"start":"11:00","end":"19:00"},"2":{"start":"11:00","end":"19:00"},"3":{"start":"11:00","end":"19:00"},"4":{"start":"11:00","end":"19:00"},"5":{"start":"11:00","end":"19:00"},"6":{"start":"11:00","end":"15:00"}}}'::jsonb
    )$$,
  'T17 a future schedule version can be stored after the current range'
);
SELECT lives_ok(
  $$SELECT public.save_schedule(
      '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"start_on":"2026-04-15","week_pattern":{"1":{"start":"08:00","end":"16:00"},"2":{"start":"08:00","end":"16:00"},"3":{"start":"08:00","end":"16:00"},"4":{"start":"08:00","end":"16:00"},"5":{"start":"08:00","end":"16:00"},"6":{"start":"08:00","end":"12:00"}}}'::jsonb
    )$$,
  'T17 an intermediate effective date keeps the later stored version'
);

RESET ROLE;
SELECT is(
  (SELECT upper(active_dates)::text FROM public.schedule_versions WHERE company_id = '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1' AND lower(active_dates) = '2026-01-01'),
  '2026-04-01',
  'T17 history before the first change stays closed on the exclusive effective date'
);
SELECT is(
  (SELECT (week_pattern->'1'->>'start') FROM public.schedule_versions WHERE company_id = '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1' AND lower(active_dates) = '2026-01-01'),
  '09:00',
  'T17 the historical weekday pattern is unchanged'
);
SELECT is(
  (SELECT lower(active_dates)::text FROM public.schedule_versions WHERE company_id = '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1' AND lower(active_dates) = '2026-05-01'),
  '2026-05-01',
  'T17 the future version remains after an intermediate save'
);
SELECT is(
  (SELECT starts_at FROM public.shift_instances WHERE employee_id = '17dddddd-dddd-dddd-dddd-ddddddddddd1' AND workday = '2026-03-02'),
  private.cairo_ts('2026-03-02', '09:00'),
  'T17 a later schedule change does not rewrite a historical shift start'
);

INSERT INTO public.branch_periods (company_id, branch_id, month_start, state, source_version)
VALUES ('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '17cccccc-cccc-cccc-cccc-ccccccccccc1', '2026-03-01', 'open', 1)
ON CONFLICT DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT ok(
  (public.close_month('17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '17cccccc-cccc-cccc-cccc-ccccccccccc1', '2026-03-01', 1)->>'ok')::boolean,
  'T17 March can close after the historical day is complete'
);
SELECT throws_ok(
  $$SELECT public.save_schedule(
      '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"branch_id":"17cccccc-cccc-cccc-cccc-ccccccccccc1","start_on":"2026-03-10","week_pattern":{"1":{"start":"09:00","end":"17:00"}}}'::jsonb
    )$$,
  'P0001',
  'period_closed',
  'T17 a closed month rejects a schedule change inside that month'
);
SELECT throws_ok(
  $$SELECT public.save_schedule(
      '17bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"branch_id":"17cccccc-cccc-cccc-cccc-ccccccccccc1","start_on":"2026-06-01","week_pattern":{"1":{"start":"09:00","end":"17:00"}}}'::jsonb,
      999
    )$$,
  'P0001',
  'version_conflict',
  'T17 a stale expected version rejects a concurrent schedule save'
);

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
