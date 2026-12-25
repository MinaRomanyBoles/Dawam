import { randomUUID } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { mkdirSync, writeFileSync, rmSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const suffix = `${Date.now().toString(36)}${Math.random().toString(36).slice(2, 8)}`;
const restoreDb = `dawam_r_${suffix}`;
const invalidDb = `dawam_rx_${suffix}`;
const authName = `dawam-t35-auth-${suffix}`;
const authPort = 55435;
const dumpPath = `/tmp/dawam-t35-${suffix}.dump`;
const encPath = `/tmp/dawam-t35-${suffix}.dump.enc`;
const keyPath = `/tmp/dawam-t35-${suffix}.key`;
const badDump = `/tmp/dawam-t35-${suffix}.bad`;
const work = join(tmpdir(), `dawam-t35-${suffix}`);
const gotrueEnv = join(work, 'gotrue.env');

function redact(text) {
  return String(text || '')
    .replace(/postgres:\/\/[^@\s]+@/gi, 'postgres://<redacted>@')
    .replace(/password=[^&\s]+/gi, 'password=<redacted>')
    .replace(/GOTRUE_JWT_SECRET=\S+/g, 'GOTRUE_JWT_SECRET=<redacted>')
    .replace(/Bearer\s+\S+/gi, 'Bearer <redacted>');
}

function sh(command, args, input) {
  const result = spawnSync(command, args, {
    encoding: 'utf8',
    input,
    maxBuffer: 64 * 1024 * 1024,
  });
  if (result.status !== 0) {
    throw new Error(
      redact(result.stderr || result.stdout || `${command} failed with ${result.status}`),
    );
  }
  return result.stdout || '';
}

function shStatus(command, args, input) {
  const result = spawnSync(command, args, {
    encoding: 'utf8',
    input,
    maxBuffer: 64 * 1024 * 1024,
  });
  return {
    status: result.status,
    stdout: result.stdout || '',
    stderr: redact(result.stderr || ''),
  };
}

function psql(db, sql, user = 'postgres') {
  return sh(
    'wsl',
    [
      'docker',
      'exec',
      '-i',
      'supabase_db_dawam_app',
      'psql',
      '-U',
      user,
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

function rewriteDatabaseUrl(url, dbName) {
  return String(url).replace(/\/([^/?]+)(\?.*)?$/, `/${dbName}$2`);
}

mkdirSync(work, { recursive: true });

const companyId = randomUUID();
const managerId = randomUUID();
const branchId = randomUUID();
const employeeId = randomUUID();
const assignmentId = randomUUID();
const identityId = randomUUID();
const email = `acc-t35-${suffix}@example.test`;
const password = `T35-${suffix}-pass`;
let createdRestore = false;
let createdInvalid = false;
let startedAuth = false;
let closureId = '';
let result = null;
let exitCode = 0;
let diagnostic = '';

function cleanupWorkingFixtures() {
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
DELETE FROM public.punch_revisions WHERE company_id = '${companyId}';
DELETE FROM public.punches WHERE company_id = '${companyId}';
DELETE FROM public.shift_instances WHERE company_id = '${companyId}';
DELETE FROM public.assignments WHERE company_id = '${companyId}';
DELETE FROM public.employee_secrets WHERE company_id = '${companyId}';
DELETE FROM public.schedule_versions WHERE company_id = '${companyId}';
DELETE FROM public.employees WHERE company_id = '${companyId}';
DELETE FROM public.branches WHERE company_id = '${companyId}';
DELETE FROM public.companies WHERE id = '${companyId}';
DELETE FROM auth.identities WHERE user_id = '${managerId}';
DELETE FROM auth.users WHERE id = '${managerId}';
`,
  );
}

try {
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
  extensions.crypt('${password}', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now(), '', '', '', ''
);
INSERT INTO auth.identities (
  id, user_id, identity_data, provider, provider_id, last_sign_in_at, created_at, updated_at
) VALUES (
  '${identityId}', '${managerId}',
  json_build_object('sub', '${managerId}', 'email', '${email}'),
  'email', '${managerId}', now(), now(), now()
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
  closureId = psql(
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
SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '${invalidDb}' AND pid <> pg_backend_pid();
DROP DATABASE IF EXISTS ${invalidDb};
CREATE DATABASE ${invalidDb};
`,
  );
  createdInvalid = true;
  sh('wsl', ['bash', '-lc', `printf 'not-a-valid-dump' > ${badDump}`]);
  const invalidRestore = shStatus('wsl', [
    'bash',
    '-lc',
    `docker exec -i supabase_db_dawam_app pg_restore -U supabase_admin -d ${invalidDb} --no-owner < ${badDump}`,
  ]);
  if (invalidRestore.status === 0) {
    throw new Error('invalid dump restore unexpectedly succeeded');
  }

  psql(
    'postgres',
    `
SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '${restoreDb}' AND pid <> pg_backend_pid();
DROP DATABASE IF EXISTS ${restoreDb};
CREATE DATABASE ${restoreDb};
GRANT CONNECT ON DATABASE ${restoreDb} TO postgres, authenticated, anon, service_role, supabase_auth_admin, authenticator;
`,
  );
  createdRestore = true;
  psql(
    restoreDb,
    `
DROP SCHEMA IF EXISTS public CASCADE;
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA extensions;
GRANT USAGE ON SCHEMA extensions TO postgres, anon, authenticated, service_role;
`,
  );

  const healthyRestore = shStatus('wsl', [
    'bash',
    '-lc',
    [
      `openssl enc -d -aes-256-cbc -pbkdf2 -in ${encPath} -out ${dumpPath} -pass file:${keyPath}`,
      `docker exec -i supabase_db_dawam_app pg_restore -l < ${dumpPath} > ${dumpPath}.list`,
      `sed -i '/SCHEMA - extensions/s/^/;/' ${dumpPath}.list`,
      `docker cp ${dumpPath} supabase_db_dawam_app:/tmp/dawam-t35-restore.dump`,
      `docker cp ${dumpPath}.list supabase_db_dawam_app:/tmp/dawam-t35-restore.list`,
      `docker exec supabase_db_dawam_app pg_restore -U supabase_admin -d ${restoreDb} --exit-on-error -L /tmp/dawam-t35-restore.list /tmp/dawam-t35-restore.dump`,
    ].join(' && '),
  ]);
  if (healthyRestore.status !== 0) {
    throw new Error(
      `healthy restore failed status=${healthyRestore.status} ${healthyRestore.stderr.slice(0, 400)}`,
    );
  }

  psql(
    restoreDb,
    `
GRANT CONNECT ON DATABASE ${restoreDb} TO supabase_auth_admin, authenticator, authenticated, anon, service_role;
GRANT USAGE, CREATE ON SCHEMA auth TO supabase_auth_admin;
GRANT ALL ON ALL TABLES IN SCHEMA auth TO supabase_auth_admin;
GRANT ALL ON ALL SEQUENCES IN SCHEMA auth TO supabase_auth_admin;
GRANT ALL ON ALL FUNCTIONS IN SCHEMA auth TO supabase_auth_admin;
ALTER ROLE supabase_auth_admin IN DATABASE ${restoreDb} SET search_path TO auth, public, extensions;
ALTER SCHEMA auth OWNER TO supabase_auth_admin;
`,
    'supabase_admin',
  );

  const restoredClosure = psql(
    restoreDb,
    `SELECT id FROM public.closures WHERE id = '${closureId}';`,
  );
  const grants = psql(
    restoreDb,
    `
SELECT has_table_privilege('authenticated', 'public.companies', 'SELECT')::text
  || '|' || has_table_privilege('anon', 'public.companies', 'SELECT')::text
  || '|' || has_schema_privilege('authenticated', 'private', 'USAGE')::text;
`,
  );
  const [authSelect, anonSelect, privateUsage] = grants.split('|');
  const rlsOwn = psql(
    restoreDb,
    `
SELECT set_config('request.jwt.claims', '{"sub":"${managerId}","role":"authenticated"}', false);
SELECT set_config('request.jwt.claim.sub', '${managerId}', false);
SET ROLE authenticated;
SELECT count(*) FROM public.companies WHERE id = '${companyId}';
`,
  );
  const rlsOther = psql(
    restoreDb,
    `
SELECT set_config('request.jwt.claims', '{"sub":"${managerId}","role":"authenticated"}', false);
SELECT set_config('request.jwt.claim.sub', '${managerId}', false);
SET ROLE authenticated;
SELECT count(*) FROM public.companies WHERE id <> '${companyId}';
`,
  );
  const otherOwner = psql(
    'postgres',
    `SELECT owner_id FROM public.companies WHERE id <> '${companyId}' LIMIT 1;`,
  );

  const inspect = JSON.parse(sh('wsl', ['docker', 'inspect', 'supabase_auth_dawam_app']));
  const network = Object.keys(inspect[0].NetworkSettings.Networks)[0];
  const envLines = inspect[0].Config.Env.map((line) => {
    if (line.startsWith('GOTRUE_DB_DATABASE_URL=')) {
      return `GOTRUE_DB_DATABASE_URL=${rewriteDatabaseUrl(line.slice('GOTRUE_DB_DATABASE_URL='.length), restoreDb)}`;
    }
    if (line.startsWith('API_EXTERNAL_URL=')) {
      return `API_EXTERNAL_URL=http://127.0.0.1:${authPort}`;
    }
    return line;
  });
  writeFileSync(gotrueEnv, `${envLines.join('\n')}\n`);
  const envWsl = gotrueEnv.replace(/\\/g, '/').replace(/^([A-Za-z]):/, (_, d) => `/mnt/${d.toLowerCase()}`);
  sh('wsl', ['docker', 'rm', '-f', authName]);
  sh('wsl', [
    'docker',
    'run',
    '-d',
    '--name',
    authName,
    '--network',
    network,
    '--env-file',
    envWsl,
    '-p',
    `${authPort}:9999`,
    inspect[0].Config.Image,
  ]);
  startedAuth = true;

  let health = 0;
  for (let i = 0; i < 40; i++) {
    try {
      const ping = await fetch(`http://127.0.0.1:${authPort}/health`);
      health = ping.status;
      if (ping.ok) break;
    } catch {
      health = 0;
    }
    await new Promise((resolve) => setTimeout(resolve, 500));
  }
  if (health !== 200) {
    const logs = shStatus('wsl', ['docker', 'logs', '--tail', '80', authName]);
    writeFileSync(join(tmpdir(), 'dawam-t35-auth.log'), `${logs.stdout}\n${logs.stderr}`);
    throw new Error(
      `restored auth health ${health} ${(logs.stderr || logs.stdout).slice(0, 1200)}`,
    );
  }

  const login = await fetch(`http://127.0.0.1:${authPort}/token?grant_type=password`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password }),
  });
  const loginBody = await login.json().catch(() => ({}));
  const loginOk =
    login.status === 200 &&
    typeof loginBody.access_token === 'string' &&
    loginBody.user?.id === managerId;

  const elapsedMs = Date.now() - started;
  result = {
    dumpAt,
    elapsedMs,
    restoreDb,
    invalidDumpFailed: invalidRestore.status !== 0,
    invalidRestoreStatus: invalidRestore.status,
    closureRestored: restoredClosure === closureId,
    authenticatedSelect: authSelect === 'true',
    anonSelectDenied: anonSelect !== 'true',
    privateUsageDenied: privateUsage !== 'true',
    rlsOwnCompany: rlsOwn.split('\n').at(-1) === '1',
    rlsOtherCompaniesHidden: rlsOther.split('\n').at(-1) === '0',
    otherCompanyExistsOnWorkingDb: Boolean(otherOwner),
    restoredAuthHealth: health,
    restoredAuthLogin: loginOk,
    cronOnRestoreDb: psql(
      restoreDb,
      `SELECT count(*) FROM pg_extension WHERE extname = 'pg_cron';`,
    ),
    rpoNote: 'manual encrypted dump immediately before restore; not a scheduled 24h job',
    rtoWithin8h: elapsedMs < 8 * 60 * 60 * 1000,
  };
  if (
    !result.invalidDumpFailed ||
    !result.closureRestored ||
    !result.authenticatedSelect ||
    !result.anonSelectDenied ||
    !result.privateUsageDenied ||
    !result.rlsOwnCompany ||
    !result.rlsOtherCompaniesHidden ||
    !result.restoredAuthLogin
  ) {
    throw new Error(JSON.stringify(result));
  }
  writeFileSync(join(tmpdir(), 'dawam-t35-result.json'), JSON.stringify(result, null, 2));
  console.log(JSON.stringify(result));
} catch (error) {
  exitCode = 1;
  diagnostic = redact(error instanceof Error ? error.message : String(error));
  console.error(diagnostic);
} finally {
  try {
    if (startedAuth) {
      spawnSync('wsl', ['docker', 'rm', '-f', authName], { encoding: 'utf8' });
    }
  } catch {
    // keep going
  }
  try {
    if (createdRestore) {
      psql(
        'postgres',
        `
SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '${restoreDb}' AND pid <> pg_backend_pid();
DROP DATABASE IF EXISTS ${restoreDb};
`,
      );
    }
    if (createdInvalid) {
      psql(
        'postgres',
        `
SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '${invalidDb}' AND pid <> pg_backend_pid();
DROP DATABASE IF EXISTS ${invalidDb};
`,
      );
    }
  } catch (cleanupError) {
    exitCode = 1;
    diagnostic = redact(
      `${diagnostic} cleanup: ${cleanupError instanceof Error ? cleanupError.message : cleanupError}`,
    );
  }
  try {
    cleanupWorkingFixtures();
  } catch (fixtureError) {
    exitCode = 1;
    diagnostic = redact(
      `${diagnostic} fixtures: ${fixtureError instanceof Error ? fixtureError.message : fixtureError}`,
    );
  }
  spawnSync(
    'wsl',
    [
      'bash',
      '-lc',
      `rm -f ${dumpPath} ${dumpPath}.list ${encPath} ${keyPath} ${badDump}; docker exec supabase_db_dawam_app rm -f /tmp/dawam-t35-restore.dump /tmp/dawam-t35-restore.list`,
    ],
    { encoding: 'utf8' },
  );
  if (existsSync(work)) {
    rmSync(work, { recursive: true, force: true });
  }
}

if (exitCode !== 0) {
  process.exit(exitCode);
}
