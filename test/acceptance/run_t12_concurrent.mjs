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
  return { status: res.status, data };
}

psql(readFileSync('test/acceptance/cleanup_http_leftovers.sql', 'utf8'));

const env = envFile();
const anon = env.SUPABASE_ANON_KEY;
const health = await jsonFetch(`${API}/auth/v1/health`);
if (health.status !== 200) throw new Error('local health failed');

const run = Date.now().toString().slice(-6);
const companyId = randomUUID();
const managerId = randomUUID();
const branchId = randomUUID();
const empId = randomUUID();
const asgId = randomUUID();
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
INSERT INTO public.employees (company_id, id, employee_code, name) VALUES ('${companyId}', '${empId}', '${code}', 'T12 Emp');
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
`);

const headers = { apikey: anon, Authorization: `Bearer ${anon}`, 'Content-Type': 'application/json' };

async function punch(requestId) {
  const prep = await jsonFetch(`${API}/functions/v1/prepare-punch`, {
    method: 'POST',
    headers,
    body: { request_id: requestId, employee_code: code, pin, action: 'IN' },
  });
  const rec = await jsonFetch(`${API}/functions/v1/record-punch`, {
    method: 'POST',
    headers,
    body: {
      request_id: requestId,
      challenge: prep.data?.challenge,
      location: {
        lat: 30.0444,
        lng: 31.2357,
        accuracy_m: 8,
        measured_at: new Date().toISOString(),
      },
    },
  });
  return { prep: prep.status, rec: rec.status, accepted: rec.data?.accepted === true, error: rec.data?.error ?? prep.data?.error ?? null };
}

const [a, b] = await Promise.all([punch(randomUUID()), punch(randomUUID())]);
const punches = psql(`SELECT count(*) FROM public.punches WHERE employee_id = '${empId}';`);
console.log(JSON.stringify({ a, b, punches, acceptedCount: [a, b].filter((row) => row.accepted).length }, null, 2));
psql(readFileSync('test/acceptance/cleanup_http_leftovers.sql', 'utf8'));
