import { randomUUID } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const API = 'http://127.0.0.1:54321';

function assertLocal() {
  const health = spawnSync(
    process.platform === 'win32' ? 'powershell' : 'curl',
    process.platform === 'win32'
      ? ['-NoProfile', '-Command', `(Invoke-WebRequest -Uri '${API}/auth/v1/health' -UseBasicParsing -TimeoutSec 5).StatusCode`]
      : ['-fsS', `${API}/auth/v1/health`],
    { encoding: 'utf8' },
  );
  const out = `${health.stdout || ''}`.trim();
  if (health.status !== 0 || (process.platform === 'win32' && out !== '200')) {
    throw new Error('local API is not reachable on 127.0.0.1:54321');
  }
}

function psql(sql) {
  const result = spawnSync(
    'wsl',
    ['docker', 'exec', '-i', 'supabase_db_dawam_app', 'psql', '-U', 'postgres', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1', '-t', '-A'],
    { input: sql, encoding: 'utf8' },
  );
  if (result.status !== 0) {
    throw new Error(result.stderr || result.stdout || 'psql failed');
  }
  return (result.stdout || '').trim();
}

function cleanup() {
  psql(`
DO $$
DECLARE
  cid uuid;
BEGIN
  FOR cid IN SELECT id FROM public.companies WHERE name LIKE 'ACC-LIVE-%'
  LOOP
    DELETE FROM public.report_rows WHERE company_id = cid;
    DELETE FROM public.report_runs WHERE company_id = cid;
    DELETE FROM public.closures WHERE company_id = cid;
    DELETE FROM public.branch_periods WHERE company_id = cid;
    DELETE FROM public.alerts WHERE company_id = cid;
    DELETE FROM public.audit_events WHERE company_id = cid;
    DELETE FROM public.operational_days WHERE company_id = cid;
    DELETE FROM public.reviews WHERE company_id = cid;
    DELETE FROM public.intervals WHERE company_id = cid;
    DELETE FROM public.punch_revisions WHERE company_id = cid;
    DELETE FROM public.location_evidence WHERE company_id = cid;
    DELETE FROM public.punches WHERE company_id = cid;
    DELETE FROM public.punch_attempts WHERE company_id = cid;
    DELETE FROM public.policy_versions WHERE company_id = cid;
    DELETE FROM public.sessions WHERE company_id = cid;
    DELETE FROM public.branch_tokens WHERE company_id = cid;
    DELETE FROM public.exceptions WHERE company_id = cid;
    DELETE FROM public.transfers WHERE company_id = cid;
    DELETE FROM public.shift_instances WHERE company_id = cid;
    DELETE FROM public.assignments WHERE company_id = cid;
    DELETE FROM public.schedule_versions WHERE company_id = cid;
    DELETE FROM public.employee_secrets WHERE company_id = cid;
    DELETE FROM public.employees WHERE company_id = cid;
    DELETE FROM public.departments WHERE company_id = cid;
    DELETE FROM public.branches WHERE company_id = cid;
    DELETE FROM public.companies WHERE id = cid;
  END LOOP;
  DELETE FROM auth.identities WHERE user_id IN (SELECT id FROM auth.users WHERE email LIKE 'acc-live-%@example.test');
  DELETE FROM auth.users WHERE email LIKE 'acc-live-%@example.test';
END $$;
`);
}

assertLocal();
cleanup();

const run = Date.now().toString().slice(-6);
const companyId = randomUUID();
const managerId = randomUUID();
const branchLoc = randomUUID();
const branchOpen = randomUUID();
const empIn = randomUUID();
const empOut = randomUUID();
const empOpen = randomUUID();
const empT15 = randomUUID();
const empT15Ar = randomUUID();
const empOutEn = randomUUID();
const empHist = randomUUID();
const empDst = randomUUID();
const empGap = randomUUID();
const empQuiet = randomUUID();
const asg = {
  inn: randomUUID(),
  out: randomUUID(),
  open: randomUUID(),
  t15: randomUUID(),
  t15ar: randomUUID(),
  outEn: randomUUID(),
  hist: randomUUID(),
  dst: randomUUID(),
  gap: randomUUID(),
  quiet: randomUUID(),
};
const sessLoc = randomUUID();
const sessOpen = randomUUID();
const shiftHist = randomUUID();
const shiftDst = randomUUID();
const shiftGap = randomUUID();
const punchOutIn = randomUUID();
const punchT15In = randomUUID();
const punchOutEnIn = randomUUID();
const punchHistIn = randomUUID();
const punchDstIn = randomUUID();
const punchGapIn = randomUUID();

const email = `acc-live-${run}@example.test`;
const password = `Acc-${randomUUID()}`;
const pin = `${100000 + (Number(run) % 899999)}`.slice(0, 6);
const code = (n) => `91${run}${n}`;

const sql = `
INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change_token_new, email_change
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  '${managerId}',
  'authenticated', 'authenticated', '${email}',
  extensions.crypt('${password}', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now(), '', '', '', ''
);
INSERT INTO auth.identities (
  id, user_id, identity_data, provider, provider_id, last_sign_in_at, created_at, updated_at
) VALUES (
  '${managerId}', '${managerId}',
  '{"sub":"${managerId}","email":"${email}"}',
  'email', '${managerId}', now(), now(), now()
);
INSERT INTO public.companies (id, owner_id, name)
VALUES ('${companyId}', '${managerId}', 'ACC-LIVE-${run}');
INSERT INTO public.branches (company_id, id, name, latitude, longitude, location_required) VALUES
('${companyId}', '${branchLoc}', 'Loc', 30.0444, 31.2357, true),
('${companyId}', '${branchOpen}', 'Open', 30.0444, 31.2357, false);
INSERT INTO public.employees (company_id, id, employee_code, name) VALUES
('${companyId}', '${empIn}', '${code(1)}', 'IN Emp'),
('${companyId}', '${empOut}', '${code(2)}', 'OUT Emp'),
('${companyId}', '${empOpen}', '${code(3)}', 'Open Emp'),
('${companyId}', '${empT15}', '${code(4)}', 'T15 Emp'),
('${companyId}', '${empT15Ar}', '${code(8)}', 'T15 AR Emp'),
('${companyId}', '${empOutEn}', '${code(9)}', 'OUT EN Emp'),
('${companyId}', '${empHist}', '${code(5)}', 'Hist Emp'),
('${companyId}', '${empDst}', '${code(6)}', 'Dst Emp'),
('${companyId}', '${empGap}', '${code(7)}', 'Gap Emp'),
('${companyId}', '${empQuiet}', '${code(10)}', 'Quiet Emp');
INSERT INTO public.employee_secrets (company_id, employee_id, pin_hash, credential_version)
SELECT '${companyId}', id, extensions.crypt('${pin}', extensions.gen_salt('bf')), 1
FROM public.employees WHERE company_id = '${companyId}';
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason) VALUES
('${companyId}', '${asg.inn}', '${empIn}', '${branchLoc}', daterange('2026-01-01', NULL, '[)'), 'hire'),
('${companyId}', '${asg.out}', '${empOut}', '${branchLoc}', daterange('2026-01-01', NULL, '[)'), 'hire'),
('${companyId}', '${asg.open}', '${empOpen}', '${branchOpen}', daterange('2026-01-01', NULL, '[)'), 'hire'),
('${companyId}', '${asg.t15}', '${empT15}', '${branchLoc}', daterange('2026-01-01', NULL, '[)'), 'hire'),
('${companyId}', '${asg.t15ar}', '${empT15Ar}', '${branchLoc}', daterange('2026-01-01', NULL, '[)'), 'hire'),
('${companyId}', '${asg.outEn}', '${empOutEn}', '${branchLoc}', daterange('2026-01-01', NULL, '[)'), 'hire'),
('${companyId}', '${asg.hist}', '${empHist}', '${branchLoc}', daterange('2026-01-01', NULL, '[)'), 'hire'),
('${companyId}', '${asg.dst}', '${empDst}', '${branchLoc}', daterange('2026-01-01', NULL, '[)'), 'hire'),
('${companyId}', '${asg.gap}', '${empGap}', '${branchLoc}', daterange('2026-01-01', NULL, '[)'), 'hire'),
('${companyId}', '${asg.quiet}', '${empQuiet}', '${branchOpen}', daterange('2026-01-01', NULL, '[)'), 'hire');
INSERT INTO public.schedule_versions (company_id, active_dates, week_pattern, timezone) VALUES (
  '${companyId}', daterange('2026-01-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
);
INSERT INTO public.schedule_versions (company_id, employee_id, active_dates, week_pattern, timezone) VALUES
('${companyId}', '${empHist}', daterange('2026-01-01', NULL, '[)'), '{"1":{"start":"22:00","end":"06:00"},"2":{"start":"22:00","end":"06:00"},"3":{"start":"22:00","end":"06:00"},"4":{"start":"22:00","end":"06:00"},"5":{"start":"22:00","end":"06:00"},"6":{"start":"22:00","end":"06:00"},"7":{"start":"22:00","end":"06:00"}}'::jsonb, 'Africa/Cairo'),
('${companyId}', '${empGap}', daterange('2026-01-01', NULL, '[)'), '{"1":{"start":"22:00","end":"06:00"},"2":{"start":"22:00","end":"06:00"},"3":{"start":"22:00","end":"06:00"},"4":{"start":"22:00","end":"06:00"},"5":{"start":"22:00","end":"06:00"},"6":{"start":"22:00","end":"06:00"},"7":{"start":"22:00","end":"06:00"}}'::jsonb, 'Africa/Cairo'),
('${companyId}', '${empDst}', daterange('2026-01-01', NULL, '[)'), '{"1":{"start":"09:00","end":"23:50"},"2":{"start":"09:00","end":"23:50"},"3":{"start":"09:00","end":"23:50"},"4":{"start":"09:00","end":"23:50"},"5":{"start":"09:00","end":"23:50"},"6":{"start":"09:00","end":"23:50"},"7":{"start":"09:00","end":"23:50"}}'::jsonb, 'Africa/Cairo');
INSERT INTO public.sessions (company_id, id, branch_id, validity, state) VALUES
('${companyId}', '${sessLoc}', '${branchLoc}', tstzrange(now() - interval '1 hour', now() + interval '12 hours', '[)'), 'active'),
('${companyId}', '${sessOpen}', '${branchOpen}', tstzrange(now() - interval '1 hour', now() + interval '12 hours', '[)'), 'active');
INSERT INTO public.policy_versions (company_id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng) VALUES
('${companyId}', '${branchLoc}', '${sessLoc}', 1, false, true, 30.0444, 31.2357),
('${companyId}', '${branchOpen}', '${sessOpen}', 1, false, false, 30.0444, 31.2357);
INSERT INTO public.shift_instances (
  company_id, id, assignment_id, employee_id, branch_id, workday, starts_at, ends_at, day_kind, flags, rule_snapshot
) VALUES
('${companyId}', '${shiftHist}', '${asg.hist}', '${empHist}', '${branchLoc}', '2026-03-31', private.cairo_ts('2026-03-31','22:00'), private.cairo_ts('2026-04-01','06:00'), 'work', '{}'::jsonb, '{}'::jsonb),
('${companyId}', '${shiftDst}', '${asg.dst}', '${empDst}', '${branchLoc}', '2026-10-29', private.cairo_ts('2026-10-29','09:00'), private.cairo_ts('2026-10-29','23:50'), 'work', '{}'::jsonb, '{}'::jsonb),
('${companyId}', '${shiftGap}', '${asg.gap}', '${empGap}', '${branchLoc}', '2026-04-23', private.cairo_ts('2026-04-23','22:00'), private.cairo_ts('2026-04-24','06:00'), 'work', '{}'::jsonb, '{}'::jsonb);
INSERT INTO public.shift_instances (
  company_id, id, assignment_id, employee_id, branch_id, workday, starts_at, ends_at, day_kind, flags, rule_snapshot
)
SELECT
  '${companyId}', gen_random_uuid(), '${asg.out}', '${empOut}', '${branchLoc}',
  private.cairo_date(now() - interval '10 minutes'),
  private.cairo_ts(private.cairo_date(now() - interval '10 minutes'), '09:00'),
  private.cairo_ts(private.cairo_date(now() - interval '10 minutes'), '17:00'),
  'work', '{}'::jsonb, '{}'::jsonb;
INSERT INTO public.punches (company_id, id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason)
SELECT '${companyId}', '${punchOutIn}', '${empOut}', '${branchLoc}', '${asg.out}', s.id, 'IN', now() - interval '10 minutes', 'manual', '${managerId}', 'aged in'
FROM public.shift_instances s
WHERE s.company_id = '${companyId}' AND s.employee_id = '${empOut}'
ORDER BY s.starts_at DESC
LIMIT 1;
INSERT INTO public.punches (company_id, id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason) VALUES
('${companyId}', '${punchHistIn}', '${empHist}', '${branchLoc}', '${asg.hist}', '${shiftHist}', 'IN', private.cairo_ts('2026-03-31','22:00'), 'manual', '${managerId}', 'hist in'),
('${companyId}', '${punchDstIn}', '${empDst}', '${branchLoc}', '${asg.dst}', '${shiftDst}', 'IN', private.cairo_ts('2026-10-29','09:00'), 'manual', '${managerId}', 'dst in'),
('${companyId}', '${punchGapIn}', '${empGap}', '${branchLoc}', '${asg.gap}', '${shiftGap}', 'IN', private.cairo_ts('2026-04-23','22:00'), 'manual', '${managerId}', 'gap in');
SELECT private.rebuild_shift('${companyId}', '${shiftHist}');
SELECT private.rebuild_shift('${companyId}', '${shiftDst}');
SELECT private.rebuild_shift('${companyId}', '${shiftGap}');
INSERT INTO public.shift_instances (
  company_id, id, assignment_id, employee_id, branch_id, workday, starts_at, ends_at, day_kind, flags, rule_snapshot
)
SELECT
  '${companyId}', gen_random_uuid(), '${asg.outEn}', '${empOutEn}', '${branchLoc}',
  private.cairo_date(now() - interval '10 minutes'),
  private.cairo_ts(private.cairo_date(now() - interval '10 minutes'), '09:00'),
  private.cairo_ts(private.cairo_date(now() - interval '10 minutes'), '17:00'),
  'work', '{}'::jsonb, '{}'::jsonb;
INSERT INTO public.punches (company_id, id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason)
SELECT '${companyId}', '${punchOutEnIn}', '${empOutEn}', '${branchLoc}', '${asg.outEn}', s.id, 'IN', now() - interval '10 minutes', 'manual', '${managerId}', 'aged in'
FROM public.shift_instances s
WHERE s.company_id = '${companyId}' AND s.employee_id = '${empOutEn}'
ORDER BY s.starts_at DESC
LIMIT 1;
SELECT private.rebuild_shift('${companyId}', (SELECT shift_id FROM public.punches WHERE id = '${punchOutIn}'));
SELECT private.rebuild_shift('${companyId}', (SELECT shift_id FROM public.punches WHERE id = '${punchOutEnIn}'));
`;

psql(sql);

const reviewHist = psql(`SELECT id FROM public.reviews WHERE company_id = '${companyId}' AND shift_id = '${shiftHist}' AND kind = 'missing_out' AND status = 'open' LIMIT 1;`);
const reviewDst = psql(`SELECT id FROM public.reviews WHERE company_id = '${companyId}' AND shift_id = '${shiftDst}' AND kind = 'missing_out' AND status = 'open' LIMIT 1;`);
const reviewGap = psql(`SELECT id FROM public.reviews WHERE company_id = '${companyId}' AND shift_id = '${shiftGap}' AND kind = 'missing_out' AND status = 'open' LIMIT 1;`);

if (!reviewHist || !reviewDst || !reviewGap) {
  throw new Error('missing_out reviews were not opened for live M07 fixtures');
}

const ids = {
  run,
  companyId,
  managerId,
  branchLoc,
  empInCode: code(1),
  empOutCode: code(2),
  empOpenCode: code(3),
  empT15Code: code(4),
  empT15ArCode: code(8),
  empOutEnCode: code(9),
  empHistCode: code(5),
  empQuietCode: code(10),
  reviewHist,
  reviewDst,
  reviewGap,
  shiftHist,
  shiftDst,
  shiftGap,
};
writeFileSync('test/acceptance/live_ids.json', JSON.stringify(ids, null, 2));
const secretPath = join(tmpdir(), 'dawam-acc-live.env');
writeFileSync(
  secretPath,
  `ACC_MANAGER_EMAIL=${email}\nACC_MANAGER_PASSWORD=${password}\nACC_EMPLOYEE_PIN=${pin}\n`,
  { encoding: 'utf8' },
);
mkdirSync('test/acceptance', { recursive: true });
console.log(JSON.stringify({ ok: true, run, secretPath, reviewHist: Boolean(reviewHist) }));
