BEGIN;
SELECT plan(14);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  '40aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'authenticated', 'authenticated', 'schedule-scope@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '40aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'Scope Guard');
INSERT INTO public.branches (company_id, id, name)
VALUES
  ('40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '40cccccc-cccc-cccc-cccc-ccccccccccc1', 'HQ'),
  ('40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '40cccccc-cccc-cccc-cccc-ccccccccccc2', 'Site');
INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES ('40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '40dddddd-dddd-dddd-dddd-ddddddddddd1', '400001', 'Scope Emp');
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES (
  '40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '40eeeeee-eeee-eeee-eeee-eeeeeeeeeee1',
  '40dddddd-dddd-dddd-dddd-ddddddddddd1',
  '40cccccc-cccc-cccc-cccc-ccccccccccc1',
  daterange('2026-01-01', NULL, '[)'),
  'hire'
);

INSERT INTO public.schedule_versions (company_id, active_dates, week_pattern, timezone)
VALUES (
  '40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  daterange('2026-01-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
);

SELECT set_config('request.jwt.claims', '{"sub":"40aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '40aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', true);
SET LOCAL ROLE authenticated;

SELECT throws_ok(
  $$SELECT public.save_schedules_bulk(
      '40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_ids":[],"start_on":"2026-04-01","week_pattern":{"1":{"start":"10:00","end":"18:00"}}}'::jsonb
    )$$,
  'P0001',
  'employee_required',
  'empty employee bulk save cannot change a broader schedule'
);

SELECT throws_ok(
  $$SELECT public.save_schedule(
      '40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_id":"","start_on":"2026-04-01","week_pattern":{"1":{"start":"10:00","end":"18:00"}}}'::jsonb
    )$$,
  'P0001',
  'employee_required',
  'blank employee id cannot save a company schedule'
);

SELECT throws_ok(
  $$SELECT public.save_exception(
      '40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_id":"","kind":"shift","workday":"2026-04-02","from_on":"2026-04-02","to_on":"2026-04-02"}'::jsonb
    )$$,
  'P0001',
  'employee_required',
  'blank employee id cannot save a company dated override'
);

SELECT throws_ok(
  $$SELECT public.save_exceptions_bulk(
      '40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_ids":[""],"kind":"leave","workday":"2026-04-03","from_on":"2026-04-03","to_on":"2026-04-03"}'::jsonb
    )$$,
  'P0001',
  'employee_required',
  'blank bulk employee id cannot save exceptions'
);

SELECT throws_ok(
  $$SELECT public.save_schedule(
      '40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_id":"40dddddd-dddd-dddd-dddd-ddddddddddd9","start_on":"2026-04-01","week_pattern":{"1":{"start":"10:00","end":"18:00"}}}'::jsonb
    )$$,
  'P0001',
  'employee_scope',
  'unknown employee cannot save a schedule'
);

SELECT throws_ok(
  $$SELECT public.save_schedule(
      '40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"branch_id":"40cccccc-cccc-cccc-cccc-ccccccccccc9","start_on":"2026-04-01","week_pattern":{"1":{"start":"10:00","end":"18:00"}}}'::jsonb
    )$$,
  'P0001',
  'branch_scope',
  'unknown branch cannot save a schedule'
);

SELECT throws_ok(
  $$SELECT public.save_schedule(
      '40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_id":"40dddddd-dddd-dddd-dddd-ddddddddddd1","branch_id":"40cccccc-cccc-cccc-cccc-ccccccccccc2","start_on":"2026-04-01","week_pattern":{"1":{"start":"10:00","end":"18:00"}}}'::jsonb
    )$$,
  'P0001',
  'employee_branch_mismatch',
  'employee schedule must match the assigned branch'
);

SELECT lives_ok(
  $$SELECT public.save_schedule(
      '40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_id":"40dddddd-dddd-dddd-dddd-ddddddddddd1","start_on":"2026-04-01","week_pattern":{"1":{"start":"10:00","end":"18:00"},"2":{"start":"10:00","end":"18:00"},"3":{"start":"10:00","end":"18:00"},"4":{"start":"10:00","end":"18:00"},"5":{"start":"10:00","end":"18:00"}}}'::jsonb
    )$$,
  'assigned employee schedule save succeeds'
);

SELECT lives_ok(
  $$SELECT public.save_schedule(
      '40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_id":"40dddddd-dddd-dddd-dddd-ddddddddddd1","branch_id":"40cccccc-cccc-cccc-cccc-ccccccccccc1","start_on":"2026-05-01","week_pattern":{"1":{"start":"11:00","end":"19:00"},"2":{"start":"11:00","end":"19:00"},"3":{"start":"11:00","end":"19:00"},"4":{"start":"11:00","end":"19:00"},"5":{"start":"11:00","end":"19:00"}}}'::jsonb
    )$$,
  'matching assigned branch id still saves an employee schedule'
);

SELECT throws_ok(
  $$SELECT public.save_exception(
      '40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_id":"40dddddd-dddd-dddd-dddd-ddddddddddd1","branch_id":"40cccccc-cccc-cccc-cccc-ccccccccccc1","kind":"shift","workday":"2026-04-02","from_on":"2026-04-02","to_on":"2026-04-02"}'::jsonb
    )$$,
  'P0001',
  'exception_scope',
  'dated override cannot target both a branch and an employee'
);

SELECT throws_ok(
  $$SELECT public.save_exception(
      '40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"employee_id":"40dddddd-dddd-dddd-dddd-ddddddddddd9","kind":"shift","workday":"2026-04-02","from_on":"2026-04-02","to_on":"2026-04-02"}'::jsonb
    )$$,
  'P0001',
  'employee_scope',
  'dated override rejects an unknown employee'
);

RESET ROLE;
SELECT is(
  (SELECT count(*)::int FROM public.schedule_versions
    WHERE company_id = '40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
      AND employee_id IS NULL
      AND branch_id IS NULL
      AND lower(active_dates) = '2026-01-01'),
  1,
  'failed empty or mismatched saves leave the original company schedule in place'
);

SELECT is(
  (SELECT count(*)::int FROM public.schedule_versions
    WHERE company_id = '40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
      AND employee_id = '40dddddd-dddd-dddd-dddd-ddddddddddd1'
      AND branch_id IS NULL),
  2,
  'employee saves store employee scope after resolving the assigned branch'
);

SELECT is(
  (SELECT count(*)::int FROM public.schedule_versions
    WHERE company_id = '40bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
      AND employee_id = '40dddddd-dddd-dddd-dddd-ddddddddddd1'
      AND branch_id IS NOT NULL),
  0,
  'employee saves never persist a branch id on the employee row'
);

SELECT * FROM finish();
ROLLBACK;
