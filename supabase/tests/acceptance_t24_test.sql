BEGIN;
SELECT plan(10);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  '24aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'authenticated', 'authenticated', 'acc-t24@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name)
VALUES ('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'T24 Co');
INSERT INTO public.branches (company_id, id, name, latitude, longitude)
VALUES
  ('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24cccccc-cccc-cccc-cccc-ccccccccccc1', 'Late', 30.04, 31.23),
  ('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24cccccc-cccc-cccc-cccc-ccccccccccc2', 'Early', 30.05, 31.24);
INSERT INTO public.employees (company_id, id, employee_code, name) VALUES
('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24dddddd-dddd-dddd-dddd-ddddddddddd1', '882001', 'Late Emp'),
('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24dddddd-dddd-dddd-dddd-ddddddddddd2', '882002', 'Early Emp');
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason) VALUES
('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24eeeeee-eeee-eeee-eeee-eeeeeeeeeee1', '24dddddd-dddd-dddd-dddd-ddddddddddd1', '24cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-03-02', '2026-03-03', '[)'), 'hire'),
('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', '24dddddd-dddd-dddd-dddd-ddddddddddd2', '24cccccc-cccc-cccc-cccc-ccccccccccc2', daterange('2026-03-02', '2026-03-03', '[)'), 'hire');
INSERT INTO public.schedule_versions (company_id, branch_id, active_dates, week_pattern, timezone) VALUES
('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24cccccc-cccc-cccc-cccc-ccccccccccc1', daterange('2026-03-01', NULL, '[)'), '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb, 'Africa/Cairo'),
('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24cccccc-cccc-cccc-cccc-ccccccccccc2', daterange('2026-03-01', NULL, '[)'), '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb, 'Africa/Cairo');

CREATE TEMP TABLE t24_late AS
SELECT (private.ensure_shift('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24dddddd-dddd-dddd-dddd-ddddddddddd1', private.cairo_ts('2026-03-02', '12:00'))).*;
CREATE TEMP TABLE t24_early AS
SELECT (private.ensure_shift('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24dddddd-dddd-dddd-dddd-ddddddddddd2', private.cairo_ts('2026-03-02', '12:00'))).*;
GRANT SELECT ON t24_late TO authenticated;
GRANT SELECT ON t24_early TO authenticated;

INSERT INTO public.punches (company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason) VALUES
('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24dddddd-dddd-dddd-dddd-ddddddddddd1', '24cccccc-cccc-cccc-cccc-ccccccccccc1', '24eeeeee-eeee-eeee-eeee-eeeeeeeeeee1', (SELECT id FROM t24_late), 'IN', private.cairo_ts('2026-03-02', '08:00'), 'manual', '24aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'early in'),
('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24dddddd-dddd-dddd-dddd-ddddddddddd1', '24cccccc-cccc-cccc-cccc-ccccccccccc1', '24eeeeee-eeee-eeee-eeee-eeeeeeeeeee1', (SELECT id FROM t24_late), 'OUT', private.cairo_ts('2026-03-02', '08:30'), 'manual', '24aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'early out'),
('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24dddddd-dddd-dddd-dddd-ddddddddddd1', '24cccccc-cccc-cccc-cccc-ccccccccccc1', '24eeeeee-eeee-eeee-eeee-eeeeeeeeeee1', (SELECT id FROM t24_late), 'IN', private.cairo_ts('2026-03-02', '09:20'), 'manual', '24aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'late return'),
('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24dddddd-dddd-dddd-dddd-ddddddddddd1', '24cccccc-cccc-cccc-cccc-ccccccccccc1', '24eeeeee-eeee-eeee-eeee-eeeeeeeeeee1', (SELECT id FROM t24_late), 'OUT', private.cairo_ts('2026-03-02', '17:00'), 'manual', '24aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'late out'),
('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24dddddd-dddd-dddd-dddd-ddddddddddd2', '24cccccc-cccc-cccc-cccc-ccccccccccc2', '24eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', (SELECT id FROM t24_early), 'IN', private.cairo_ts('2026-03-02', '09:00'), 'manual', '24aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'in'),
('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24dddddd-dddd-dddd-dddd-ddddddddddd2', '24cccccc-cccc-cccc-cccc-ccccccccccc2', '24eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', (SELECT id FROM t24_early), 'OUT', private.cairo_ts('2026-03-02', '16:00'), 'manual', '24aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'early leave'),
('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24dddddd-dddd-dddd-dddd-ddddddddddd2', '24cccccc-cccc-cccc-cccc-ccccccccccc2', '24eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', (SELECT id FROM t24_early), 'IN', private.cairo_ts('2026-03-02', '18:00'), 'manual', '24aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'return'),
('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24dddddd-dddd-dddd-dddd-ddddddddddd2', '24cccccc-cccc-cccc-cccc-ccccccccccc2', '24eeeeee-eeee-eeee-eeee-eeeeeeeeeee2', (SELECT id FROM t24_early), 'OUT', private.cairo_ts('2026-03-02', '19:00'), 'manual', '24aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'final out');

SELECT private.rebuild_shift('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', (SELECT id FROM t24_late));
SELECT private.rebuild_shift('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', (SELECT id FROM t24_early));

SELECT is(
  (SELECT count(*)::int FROM public.reviews WHERE shift_id = (SELECT id FROM t24_late) AND kind = 'late_manual' AND status = 'open'),
  1,
  'T24 late return after a pre-shift pair opens one late review'
);
SELECT set_config('request.jwt.claims', '{"sub":"24aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '24aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', true);
SET LOCAL ROLE authenticated;
SELECT ok(
  (public.check_close('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24cccccc-cccc-cccc-cccc-ccccccccccc1', '2026-03-01')->>'ok')::boolean IS NOT TRUE,
  'T24 pending lateness blocks month close'
);
SELECT lives_ok(
  $$SELECT public.resolve_review(
      '24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      (SELECT id FROM public.reviews WHERE shift_id = (SELECT id FROM t24_late) AND kind = 'late_manual' AND status = 'open' LIMIT 1),
      '{"late_us":1200000000}'::jsonb,
      'manager late decision'
    )$$,
  'T24 the manager late decision is stored'
);
RESET ROLE;
SELECT private.rebuild_shift('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', (SELECT id FROM t24_late));
SELECT is(
  (SELECT count(*)::int FROM public.reviews WHERE shift_id = (SELECT id FROM t24_late) AND kind = 'late_manual'),
  1,
  'T24 the late review is not duplicated after the decision'
);
SELECT is(
  (SELECT shortfall FROM public.operational_days WHERE shift_id = (SELECT id FROM t24_late)),
  1200000000::bigint,
  'T24 late return keeps a twenty minute shortfall'
);
SET LOCAL ROLE authenticated;
SELECT ok(
  (public.check_close('24bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '24cccccc-cccc-cccc-cccc-ccccccccccc1', '2026-03-01')->>'ok')::boolean,
  'T24 close is allowed after the late decision'
);

SELECT is(
  (SELECT early FROM public.operational_days WHERE shift_id = (SELECT id FROM t24_early)),
  3600000000::bigint,
  'T24 return after shift end does not cancel one hour early leave'
);
SELECT is(
  (SELECT shortfall FROM public.operational_days WHERE shift_id = (SELECT id FROM t24_early)),
  3600000000::bigint,
  'T24 early leave keeps one hour shortfall'
);
SELECT is(
  (SELECT after_shift FROM public.operational_days WHERE shift_id = (SELECT id FROM t24_early)),
  3600000000::bigint,
  'T24 the post-shift return remains one hour overtime'
);
SELECT is(
  (SELECT recorded FROM public.operational_days WHERE shift_id = (SELECT id FROM t24_early)),
  28800000000::bigint,
  'T24 recorded time stays eight hours'
);

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
