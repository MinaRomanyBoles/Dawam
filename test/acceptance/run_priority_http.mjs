import { randomUUID } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

const API = 'http://127.0.0.1:54321';

function envFile() {
  const text = readFileSync('.env', 'utf8');
  const map = {};
  for (const line of text.split(/\r?\n/)) {
    const i = line.indexOf('=');
    if (i > 0) map[line.slice(0, i)] = line.slice(i + 1);
  }
  if (!String(map.SUPABASE_URL || '').includes('127.0.0.1')) {
    throw new Error('refusing non-local backend');
  }
  return map;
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

async function jsonFetch(url, { method = 'GET', headers = {}, body } = {}) {
  const res = await fetch(url, {
    method,
    headers,
    body: body == null ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  let data = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    data = { raw: true };
  }
  return { status: res.status, data, keys: data && typeof data === 'object' ? Object.keys(data) : [] };
}

psql(readFileSync('test/acceptance/cleanup_http_leftovers.sql', 'utf8'));

const env = envFile();
const anon = env.SUPABASE_ANON_KEY;
const health = await jsonFetch(`${API}/auth/v1/health`);
if (health.status !== 200) throw new Error('local health failed');

const run = Date.now().toString().slice(-6);
const companyId = randomUUID();
const managerId = randomUUID();
const otherId = randomUUID();
const branchId = randomUUID();
const empId = randomUUID();
const asgId = randomUUID();
const shiftId = randomUUID();
const punchId = randomUUID();
const email = `acc-http-${run}@example.test`;
const password = `Acc-${randomUUID()}`;
const pin = '246810';
const code = `92${run}`;

psql(`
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
INSERT INTO auth.identities (id, user_id, identity_data, provider, provider_id, last_sign_in_at, created_at, updated_at)
VALUES ('${managerId}', '${managerId}', '{"sub":"${managerId}","email":"${email}"}', 'email', '${managerId}', now(), now(), now());
INSERT INTO public.companies (id, owner_id, name) VALUES ('${companyId}', '${managerId}', 'ACC-HTTP-${run}');
INSERT INTO public.branches (company_id, id, name, latitude, longitude, location_required)
VALUES ('${companyId}', '${branchId}', 'HQ', 30.0444, 31.2357, true);
INSERT INTO public.employees (company_id, id, employee_code, name) VALUES ('${companyId}', '${empId}', '${code}', 'HTTP Emp');
INSERT INTO public.employee_secrets (company_id, employee_id, pin_hash, credential_version)
VALUES ('${companyId}', '${empId}', extensions.crypt('${pin}', extensions.gen_salt('bf')), 1);
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES ('${companyId}', '${asgId}', '${empId}', '${branchId}', daterange('2026-01-01', NULL, '[)'), 'hire');
INSERT INTO public.schedule_versions (company_id, active_dates, week_pattern, timezone) VALUES (
  '${companyId}', daterange('2026-01-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
);
INSERT INTO public.sessions (company_id, branch_id, validity, state)
VALUES ('${companyId}', '${branchId}', tstzrange(now() - interval '1 hour', now() + interval '8 hours', '[)'), 'active');
INSERT INTO public.policy_versions (company_id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng)
SELECT '${companyId}', '${branchId}', id, 1, false, true, 30.0444, 31.2357 FROM public.sessions WHERE company_id = '${companyId}';
INSERT INTO public.shift_instances (company_id, id, assignment_id, employee_id, branch_id, workday, starts_at, ends_at, day_kind, flags, rule_snapshot)
VALUES ('${companyId}', '${shiftId}', '${asgId}', '${empId}', '${branchId}', '2026-03-02', private.cairo_ts('2026-03-02','09:00'), private.cairo_ts('2026-03-02','17:00'), 'work', '{}'::jsonb, '{}'::jsonb);
INSERT INTO public.punches (company_id, id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason)
VALUES ('${companyId}', '${punchId}', '${empId}', '${branchId}', '${asgId}', '${shiftId}', 'OUT', private.cairo_ts('2026-03-02','17:00'), 'manual', '${managerId}', 'seed out');
`);

const tokenRes = await jsonFetch(`${API}/auth/v1/token?grant_type=password`, {
  method: 'POST',
  headers: { apikey: anon, 'Content-Type': 'application/json' },
  body: { email, password },
});
if (tokenRes.status !== 200 || !tokenRes.data?.access_token) {
  throw new Error('manager sign-in failed');
}
const jwt = tokenRes.data.access_token;
const authHeaders = {
  apikey: anon,
  Authorization: `Bearer ${jwt}`,
  'Content-Type': 'application/json',
};

const amendBody = (reason, hmUtc) => ({
  p_company_id: companyId,
  p_punch_id: punchId,
  p_expected_version: 1,
  p_action: 'OUT',
  p_occurred_at: hmUtc,
  p_voided: false,
  p_reason: reason,
});

const [a, b] = await Promise.all([
  jsonFetch(`${API}/rest/v1/rpc/amend_punch`, {
    method: 'POST',
    headers: authHeaders,
    body: amendBody('client-a', '2026-03-02T14:50:00Z'),
  }),
  jsonFetch(`${API}/rest/v1/rpc/amend_punch`, {
    method: 'POST',
    headers: authHeaders,
    body: amendBody('client-b', '2026-03-02T14:40:00Z'),
  }),
]);

const successes = [a, b].filter((r) => r.status === 200);
const conflicts = [a, b].filter((r) => r.status !== 200);
const original = psql(`SELECT occurred_at AT TIME ZONE 'UTC' FROM public.punches WHERE id = '${punchId}';`);
const version = psql(`SELECT version FROM public.punches WHERE id = '${punchId}';`);
const revisions = psql(`SELECT count(*) FROM public.punch_revisions WHERE punch_id = '${punchId}';`);
const actors = psql(`SELECT count(*) FROM public.punch_revisions WHERE punch_id = '${punchId}' AND actor_id = '${managerId}' AND reason IN ('client-a','client-b');`);

const reqIn = randomUUID();
const prep = await jsonFetch(`${API}/functions/v1/prepare-punch`, {
  method: 'POST',
  headers: { apikey: anon, Authorization: `Bearer ${anon}`, 'Content-Type': 'application/json' },
  body: { request_id: reqIn, employee_code: code, pin, action: 'IN' },
});
const rec = await jsonFetch(`${API}/functions/v1/record-punch`, {
  method: 'POST',
  headers: { apikey: anon, Authorization: `Bearer ${anon}`, 'Content-Type': 'application/json' },
  body: {
    request_id: reqIn,
    challenge: prep.data?.challenge,
    location: {
      lat: 30.0448498,
      lng: 31.2357,
      accuracy_m: 8,
      measured_at: new Date().toISOString(),
    },
  },
});

const punchCount = psql(`SELECT count(*) FROM public.punches WHERE employee_id = '${empId}' AND source = 'device';`);
const evidence = psql(`SELECT count(*) FROM public.location_evidence e JOIN public.punch_attempts a ON a.id = e.attempt_id WHERE a.request_id = '${reqIn}' AND e.verdict = 'rejected';`);

const report = {
  t26: {
    successCount: successes.length,
    conflictCount: conflicts.length,
    version,
    revisions,
    actorReasonRows: actors,
    originalPreserved: original.startsWith('2026-03-02 15:00:00'),
    twoDevice: 'untested',
  },
  t14http: {
    prepareStatus: prep.status,
    recordStatus: rec.status,
    error: rec.data?.error ?? null,
    hasDistance: rec.data?.distance_m != null,
    leakedCoordKeys: rec.keys.filter((k) => ['lat', 'lng', 'latitude', 'longitude'].includes(k)),
    devicePunches: punchCount,
    rejectedEvidence: evidence,
  },
};
console.log(JSON.stringify(report, null, 2));

psql(`
DELETE FROM public.report_rows WHERE company_id = '${companyId}';
DELETE FROM public.report_runs WHERE company_id = '${companyId}';
DELETE FROM public.closures WHERE company_id = '${companyId}';
DELETE FROM public.branch_periods WHERE company_id = '${companyId}';
DELETE FROM public.alerts WHERE company_id = '${companyId}';
DELETE FROM public.audit_events WHERE company_id = '${companyId}';
DELETE FROM public.operational_days WHERE company_id = '${companyId}';
DELETE FROM public.reviews WHERE company_id = '${companyId}';
DELETE FROM public.intervals WHERE company_id = '${companyId}';
DELETE FROM public.punch_revisions WHERE company_id = '${companyId}';
DELETE FROM public.location_evidence WHERE company_id = '${companyId}';
DELETE FROM public.punches WHERE company_id = '${companyId}';
DELETE FROM public.punch_attempts WHERE company_id = '${companyId}';
DELETE FROM public.policy_versions WHERE company_id = '${companyId}';
DELETE FROM public.sessions WHERE company_id = '${companyId}';
DELETE FROM public.shift_instances WHERE company_id = '${companyId}';
DELETE FROM public.assignments WHERE company_id = '${companyId}';
DELETE FROM public.employee_secrets WHERE company_id = '${companyId}';
DELETE FROM public.employees WHERE company_id = '${companyId}';
DELETE FROM public.schedule_versions WHERE company_id = '${companyId}';
DELETE FROM public.branches WHERE company_id = '${companyId}';
DELETE FROM public.companies WHERE id = '${companyId}';
DELETE FROM auth.identities WHERE user_id = '${managerId}';
DELETE FROM auth.users WHERE id = '${managerId}';
`);
void otherId;
