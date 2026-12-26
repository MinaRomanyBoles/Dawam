BEGIN;
SELECT plan(13);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  '30aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'authenticated', 'authenticated', 'closed-reclose@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('30bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '30aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'Closed Guard Co');

INSERT INTO public.branches (company_id, id, name, latitude, longitude)
VALUES (
  '30bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '30cccccc-cccc-cccc-cccc-ccccccccccc1',
  'Guard Branch',
  30.04,
  31.23
);

INSERT INTO public.branch_periods (company_id, branch_id, month_start, state, source_version)
VALUES (
  '30bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '30cccccc-cccc-cccc-cccc-ccccccccccc1',
  '2026-03-01',
  'open',
  1
);

SELECT set_config('request.jwt.claims', '{"sub":"30aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '30aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', true);
SET LOCAL ROLE authenticated;

SELECT ok(
  (public.check_close('30bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '30cccccc-cccc-cccc-cccc-ccccccccccc1', '2026-03-01')->>'ok')::boolean,
  'open empty branch can close'
);

CREATE TEMP TABLE _rev1 AS
SELECT public.close_month('30bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '30cccccc-cccc-cccc-cccc-ccccccccccc1', '2026-03-01', 1) AS body;

SELECT ok(
  (SELECT (body->>'ok')::boolean FROM _rev1),
  'first close succeeds'
);

SELECT ok(
  (public.check_close('30bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '30cccccc-cccc-cccc-cccc-ccccccccccc1', '2026-03-01')->>'ok')::boolean IS NOT TRUE,
  'closed month is not ready to close again'
);

SELECT ok(
  EXISTS (
    SELECT 1
    FROM jsonb_array_elements(
      public.check_close('30bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '30cccccc-cccc-cccc-cccc-ccccccccccc1', '2026-03-01')->'blockers'
    ) AS b
    WHERE b->>'reason' = 'already_closed'
  ),
  'closed month reports already_closed'
);

SELECT throws_ok(
  $$SELECT public.close_month('30bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '30cccccc-cccc-cccc-cccc-ccccccccccc1', '2026-03-01', 1)$$,
  'P0001',
  'already_closed',
  'second close is refused without a unique-constraint leak'
);

SELECT is(
  (SELECT count(*)::int FROM public.closures
    WHERE company_id = '30bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
      AND reopened_at IS NULL),
  1,
  'only one active closure remains'
);

-- Two-session stale reopen protection:
-- Session A viewed rev 1 (closure_id = _rev1.closure_id).
-- Session B reopens rev 1 and closes rev 2.
SELECT ok(
  (public.reopen_month(
    '30bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    (SELECT (body->>'closure_id')::uuid FROM _rev1),
    'Session B approved adjustment'
  )->>'ok')::boolean,
  'session B reopens revision 1'
);

CREATE TEMP TABLE _rev2 AS
SELECT public.close_month(
  '30bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '30cccccc-cccc-cccc-cccc-ccccccccccc1',
  '2026-03-01',
  2
) AS body;

SELECT is((SELECT (body->>'revision')::int FROM _rev2), 2, 'session B closes revision 2');

-- Session A attempts to reopen from its stale revision 1 closure ID.
SELECT throws_ok(
  $$SELECT public.reopen_month(
      '30bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      (SELECT (body->>'closure_id')::uuid FROM _rev1),
      'Stale session A reopen attempt'
    )$$,
  'P0001',
  'closure_inactive',
  'stale session A reopen bound to rev 1 is refused'
);

SELECT is(
  (SELECT state FROM public.branch_periods
    WHERE company_id = '30bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
      AND branch_id = '30cccccc-cccc-cccc-cccc-ccccccccccc1'
      AND month_start = '2026-03-01'),
  'closed',
  'revision 2 stays closed after stale reopen attempt'
);

SELECT is(
  (SELECT reopened_at FROM public.closures
    WHERE company_id = '30bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
      AND id = (SELECT (body->>'closure_id')::uuid FROM _rev2)),
  NULL,
  'revision 2 closure row remains active'
);

SELECT is(
  (SELECT reopen_reason FROM public.closures
    WHERE company_id = '30bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
      AND id = (SELECT (body->>'closure_id')::uuid FROM _rev1)),
  'Session B approved adjustment',
  'revision 1 original reopen reason stays intact'
);

SELECT is(
  (SELECT count(*)::int FROM public.audit_events
    WHERE company_id = '30bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
      AND action = 'reopen'),
  1,
  'no second reopen audit entry was written for the rejected stale attempt'
);

SELECT * FROM finish();
ROLLBACK;
