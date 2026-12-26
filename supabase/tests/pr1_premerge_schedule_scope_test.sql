BEGIN;
SELECT plan(12);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa3',
  'authenticated', 'authenticated', 'premerge-scope@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3', '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa3', 'Schedule Scope');
INSERT INTO public.branches (company_id, id, name)
VALUES ('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3', '26cccccc-cccc-cccc-cccc-ccccccccccc5', 'HQ');
INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES ('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3', '26dddddd-dddd-dddd-dddd-ddddddddddd6', '260006', 'Scope Emp');
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES (
  '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3',
  '26eeeeee-eeee-eeee-eeee-eeeeeeeeeee6',
  '26dddddd-dddd-dddd-dddd-ddddddddddd6',
  '26cccccc-cccc-cccc-cccc-ccccccccccc5',
  daterange('2026-01-05', '2026-02-04', '[)'),
  'hire'
);
INSERT INTO public.schedule_versions (company_id, branch_id, active_dates, week_pattern, timezone)
VALUES (
  '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3',
  '26cccccc-cccc-cccc-cccc-ccccccccccc5',
  daterange('2026-01-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
);

SELECT private.materialize_due_day('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3', '26dddddd-dddd-dddd-dddd-ddddddddddd6', d::date)
FROM generate_series(date '2026-01-05', date '2026-02-03', interval '1 day') AS d;

INSERT INTO public.branch_periods (company_id, branch_id, month_start, state, source_version)
VALUES
  ('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3', '26cccccc-cccc-cccc-cccc-ccccccccccc5', '2026-01-01', 'open', 4),
  ('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3', '26cccccc-cccc-cccc-cccc-ccccccccccc5', '2026-02-01', 'open', 7)
ON CONFLICT (company_id, branch_id, month_start) DO UPDATE
SET source_version = EXCLUDED.source_version, state = 'open';

SELECT set_config('request.jwt.claims', '{"sub":"26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa3","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '26aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa3', true);
SET LOCAL ROLE authenticated;

SELECT ok(
  (public.refresh_report(
      '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3',
      'days',
      '{"branch_id":"26cccccc-cccc-cccc-cccc-ccccccccccc5","from":"2026-01-01","to":"2026-01-31"}'::jsonb,
      '26000000-0000-0000-0000-000000000011'
    )->>'ok')::boolean,
  'January report is refreshed for January bounds'
);
SELECT ok(
  (public.refresh_report(
      '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3',
      'days',
      '{"branch_id":"26cccccc-cccc-cccc-cccc-ccccccccccc5","from":"2026-02-01","to":"2026-02-28"}'::jsonb,
      '26000000-0000-0000-0000-000000000012'
    )->>'ok')::boolean,
  'February report is refreshed for February bounds'
);

RESET ROLE;
UPDATE public.branch_periods
SET source_version = source_version + 1
WHERE company_id = '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3'
  AND branch_id = '26cccccc-cccc-cccc-cccc-ccccccccccc5'
  AND month_start = '2026-02-01';
SET LOCAL ROLE authenticated;

SELECT is(
  (public.read_last_report(
      '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3',
      'days',
      '{"branch_id":"26cccccc-cccc-cccc-cccc-ccccccccccc5","from":"2026-02-01","to":"2026-02-28"}'::jsonb
    )->>'stale')::boolean,
  true,
  'February report becomes stale after a February source change'
);
SELECT is(
  (public.read_last_report(
      '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3',
      'days',
      '{"branch_id":"26cccccc-cccc-cccc-cccc-ccccccccccc5","from":"2026-01-01","to":"2026-01-31"}'::jsonb
    )->>'stale')::boolean,
  false,
  'January report matching January bounds stays valid after a February change'
);

SELECT ok(
  (public.close_month(
      '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3',
      '26cccccc-cccc-cccc-cccc-ccccccccccc5',
      '2026-02-01',
      (public.check_close('26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3', '26cccccc-cccc-cccc-cccc-ccccccccccc5', '2026-02-01')->>'source_version')::bigint
    )->>'ok')::boolean,
  'February can close after due days exist'
);

SELECT throws_ok(
  $$SELECT public.save_schedule(
      '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3',
      '{"branch_id":"26cccccc-cccc-cccc-cccc-ccccccccccc5","start_on":"2026-01-15","week_pattern":{"1":{"start":"10:00","end":"18:00"},"2":{"start":"10:00","end":"18:00"},"3":{"start":"10:00","end":"18:00"},"4":{"start":"10:00","end":"18:00"},"5":{"start":"10:00","end":"18:00"},"6":{"start":"10:00","end":"18:00"},"7":{"start":"10:00","end":"18:00"}}}'::jsonb
    )$$,
  'P0001',
  'period_closed',
  'an open-ended January schedule change is rejected while February is closed'
);

RESET ROLE;
SELECT is(
  (SELECT (week_pattern->'1'->>'start') FROM public.schedule_versions WHERE company_id = '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3' AND branch_id = '26cccccc-cccc-cccc-cccc-ccccccccccc5' AND lower(active_dates) = '2026-01-01'),
  '09:00',
  'rejected closed-month schedule change leaves the January pattern unchanged'
);

SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.reopen_month(
      '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3',
      (SELECT c.id FROM public.closures c JOIN public.branch_periods p ON p.company_id = c.company_id AND p.id = c.period_id WHERE c.company_id = '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3' AND p.month_start = '2026-02-01' AND c.reopened_at IS NULL),
      'reopen February to apply a retroactive schedule'
    )$$,
  'February can be reopened with a documented reason'
);

RESET ROLE;
CREATE TEMP TABLE scope_versions AS
SELECT
  (SELECT source_version FROM public.branch_periods WHERE company_id = '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3' AND month_start = '2026-01-01') AS jan_before,
  (SELECT source_version FROM public.branch_periods WHERE company_id = '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3' AND month_start = '2026-02-01') AS feb_before,
  (SELECT count(*) FROM public.branch_periods WHERE company_id = '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3') AS periods_before;

SET LOCAL ROLE authenticated;
SELECT lives_ok(
  $$SELECT public.save_schedule(
      '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3',
      '{"branch_id":"26cccccc-cccc-cccc-cccc-ccccccccccc5","start_on":"2026-01-15","week_pattern":{"1":{"start":"10:00","end":"18:00"},"2":{"start":"10:00","end":"18:00"},"3":{"start":"10:00","end":"18:00"},"4":{"start":"10:00","end":"18:00"},"5":{"start":"10:00","end":"18:00"},"6":{"start":"10:00","end":"18:00"},"7":{"start":"10:00","end":"18:00"}}}'::jsonb
    )$$,
  'retroactive open-ended schedule save succeeds after February is reopened'
);

RESET ROLE;
SELECT ok(
  (SELECT source_version FROM public.branch_periods WHERE company_id = '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3' AND month_start = '2026-01-01')
    > (SELECT jan_before FROM scope_versions),
  'January source version bumps after the retroactive open-ended change'
);
SELECT ok(
  (SELECT source_version FROM public.branch_periods WHERE company_id = '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3' AND month_start = '2026-02-01')
    > (SELECT feb_before FROM scope_versions),
  'later existing open February version also bumps for an open-ended January change'
);
SELECT is(
  (SELECT count(*)::int FROM public.branch_periods WHERE company_id = '26bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb3'),
  (SELECT periods_before::int FROM scope_versions),
  'open-ended schedule save does not create an endless chain of future months'
);

SELECT * FROM finish();
ROLLBACK;
