import { randomUUID } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { mkdirSync, writeFileSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

function sh(command, args, input) {
  const result = spawnSync(command, args, {
    encoding: 'utf8',
    input,
    maxBuffer: 64 * 1024 * 1024,
  });
  if (result.status !== 0) {
    throw new Error(result.stderr || result.stdout || `${command} failed`);
  }
  return result.stdout || '';
}

function psql(db, sql) {
  return sh(
    'wsl',
    [
      'docker',
      'exec',
      '-i',
      'supabase_db_dawam_app',
      'psql',
      '-U',
      'postgres',
      '-d',
      db,
      '-v',
      'ON_ERROR_STOP=1',
      '-t',
      '-A',
    ],
    sql,
  ).trim();
}

const work = join(tmpdir(), `dawam-t35-${Date.now()}`);
mkdirSync(work, { recursive: true });
const dumpPath = '/tmp/dawam-t35.dump';
const encPath = '/tmp/dawam-t35.dump.enc';
const keyPath = '/tmp/dawam-t35.key';

psql(
  'postgres',
  `
DO $$
DECLARE cid uuid;
BEGIN
  FOR cid IN SELECT id FROM public.companies WHERE name = 'ACC-T35-RESTORE'
  LOOP
    DELETE FROM public.closures WHERE company_id = cid;
    DELETE FROM public.branch_periods WHERE company_id = cid;
    DELETE FROM public.alerts WHERE company_id = cid;
    DELETE FROM public.audit_events WHERE company_id = cid;
    DELETE FROM public.operational_days WHERE company_id = cid;
    DELETE FROM public.reviews WHERE company_id = cid;
    DELETE FROM public.intervals WHERE company_id = cid;
    DELETE FROM public.punch_revisions WHERE company_id = cid;
    DELETE FROM public.punches WHERE company_id = cid;
    DELETE FROM public.shift_instances WHERE company_id = cid;
    DELETE FROM public.assignments WHERE company_id = cid;
    DELETE FROM public.employee_secrets WHERE company_id = cid;
    DELETE FROM public.schedule_versions WHERE company_id = cid;
    DELETE FROM public.employees WHERE company_id = cid;
    DELETE FROM public.branches WHERE company_id = cid;
    DELETE FROM public.companies WHERE id = cid;
  END LOOP;
  DELETE FROM auth.users WHERE email LIKE 'acc-t35-%@example.test';
END $$;
`,
);

const companyId = randomUUID();
const managerId = randomUUID();
const branchId = randomUUID();
const employeeId = randomUUID();
const assignmentId = randomUUID();
const email = `acc-t35-${Date.now()}@example.test`;

psql(
  'postgres',
  `
INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change_token_new, email_change
) VALUES (
  '00000000-0000-0000-0000-000000000000', '${managerId}',
  'authenticated', 'authenticated', '${email}',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now(), '', '', '', ''
);
INSERT INTO public.companies (id, owner_id, name)
VALUES ('${companyId}', '${managerId}', 'ACC-T35-RESTORE');
INSERT INTO public.branches (company_id, id, name)
VALUES ('${companyId}', '${branchId}', 'Restore HQ');
INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES ('${companyId}', '${employeeId}', '350001', 'Restore Emp');
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES ('${companyId}', '${assignmentId}', '${employeeId}', '${branchId}', daterange('2026-03-01', '2026-04-01', '[)'), 'hire');
INSERT INTO public.schedule_versions (company_id, active_dates, week_pattern, timezone) VALUES (
  '${companyId}', daterange('2026-01-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
);
`,
);

psql(
  'postgres',
  `
SELECT private.materialize_due_day('${companyId}', '${employeeId}', d::date)
FROM generate_series(date '2026-03-01', date '2026-03-31', interval '1 day') AS d;
`,
);

const closeBefore = psql(
  'postgres',
  `
SELECT set_config('request.jwt.claims', '{"sub":"${managerId}","role":"authenticated"}', false);
SELECT set_config('request.jwt.claim.sub', '${managerId}', false);
SET ROLE authenticated;
SELECT public.close_month('${companyId}', '${branchId}', '2026-03-01', (
  SELECT (public.check_close('${companyId}', '${branchId}', '2026-03-01')->>'source_version')::int
));
RESET ROLE;
`,
);
if (!closeBefore.includes('closure_id') && !closeBefore.includes('ok')) {
  // close_month returns jsonb; keep going if a closure row exists.
}
const closureId = psql(
  'postgres',
  `SELECT c.id FROM public.closures c JOIN public.branch_periods p ON p.company_id = c.company_id AND p.id = c.period_id WHERE c.company_id = '${companyId}' AND p.branch_id = '${branchId}' AND c.reopened_at IS NULL LIMIT 1;`,
);
if (!closureId) {
  throw new Error(`pre-backup close missing: ${closeBefore.slice(0, 200)}`);
}

const started = Date.now();
sh('wsl', [
  'bash',
  '-lc',
  `openssl rand -hex 32 > ${keyPath} && docker exec supabase_db_dawam_app pg_dump -U postgres -d postgres -Fc -n public -n auth -n private -n extensions > ${dumpPath} && openssl enc -aes-256-cbc -salt -pbkdf2 -in ${dumpPath} -out ${encPath} -pass file:${keyPath} && rm -f ${dumpPath}`,
]);
const dumpAt = new Date().toISOString();

psql(
  'postgres',
  `
SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = 'dawam_restore' AND pid <> pg_backend_pid();
DROP DATABASE IF EXISTS dawam_restore;
CREATE DATABASE dawam_restore;
`,
);
psql(
  'dawam_restore',
  `
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
`,
);

sh('wsl', [
  'bash',
  '-lc',
  `openssl enc -d -aes-256-cbc -pbkdf2 -in ${encPath} -out ${dumpPath} -pass file:${keyPath} && docker exec -i supabase_db_dawam_app pg_restore -U postgres -d dawam_restore --no-owner --no-acl < ${dumpPath}; exit 0`,
]);

const restoredClosure = psql(
  'dawam_restore',
  `SELECT id FROM public.closures WHERE id = '${closureId}';`,
);
const restoredUser = psql(
  'dawam_restore',
  `SELECT count(*) FROM auth.users WHERE id = '${managerId}' AND email_confirmed_at IS NOT NULL;`,
);
const restoredLogin = psql(
  'dawam_restore',
  `SELECT (encrypted_password = extensions.crypt('local-pass'::text, encrypted_password)) FROM auth.users WHERE id = '${managerId}';`,
);
const otherCompany = psql(
  'dawam_restore',
  `SELECT count(*) FROM public.companies WHERE id <> '${companyId}' AND name = 'ACC-T35-RESTORE';`,
);
const cronOutside = psql(
  'dawam_restore',
  `SELECT count(*) FROM pg_extension WHERE extname = 'pg_cron';`,
);
const elapsedMs = Date.now() - started;

psql(
  'postgres',
  `
DELETE FROM public.closures WHERE company_id = '${companyId}';
DELETE FROM public.branch_periods WHERE company_id = '${companyId}';
DELETE FROM public.alerts WHERE company_id = '${companyId}';
DELETE FROM public.audit_events WHERE company_id = '${companyId}';
DELETE FROM public.operational_days WHERE company_id = '${companyId}';
DELETE FROM public.reviews WHERE company_id = '${companyId}';
DELETE FROM public.intervals WHERE company_id = '${companyId}';
DELETE FROM public.shift_instances WHERE company_id = '${companyId}';
DELETE FROM public.assignments WHERE company_id = '${companyId}';
DELETE FROM public.schedule_versions WHERE company_id = '${companyId}';
DELETE FROM public.employees WHERE company_id = '${companyId}';
DELETE FROM public.branches WHERE company_id = '${companyId}';
DELETE FROM public.companies WHERE id = '${companyId}';
DELETE FROM auth.users WHERE id = '${managerId}';
SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = 'dawam_restore' AND pid <> pg_backend_pid();
DROP DATABASE IF EXISTS dawam_restore;
`,
);
sh('wsl', ['bash', '-lc', `rm -f ${dumpPath} ${encPath} ${keyPath}`]);
rmSync(work, { recursive: true, force: true });

const result = {
  dumpAt,
  elapsedMs,
  closureRestored: restoredClosure === closureId,
  confirmedUserRestored: restoredUser === '1',
  passwordHashRestored: restoredLogin === 't',
  isolatedCompanyOnly: otherCompany === '0',
  cronOnRestoreDb: cronOutside,
  rpoNote: 'manual encrypted dump immediately before restore; not a scheduled 24h job',
  rtoWithin8h: elapsedMs < 8 * 60 * 60 * 1000,
};
writeFileSync(join(tmpdir(), 'dawam-t35-result.json'), JSON.stringify(result, null, 2));
if (!result.closureRestored || !result.confirmedUserRestored || !result.passwordHashRestored) {
  throw new Error(JSON.stringify(result));
}
console.log(JSON.stringify(result));
