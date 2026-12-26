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

function percentile(values, p) {
  if (!values.length) return null;
  const sorted = [...values].sort((a, b) => a - b);
  const idx = Math.min(sorted.length - 1, Math.ceil((p / 100) * sorted.length) - 1);
  return sorted[idx];
}

const env = envFile();
const headers = {
  apikey: env.SUPABASE_ANON_KEY,
  Authorization: `Bearer ${env.SUPABASE_ANON_KEY}`,
  'Content-Type': 'application/json',
};

psql(`
DO $$
DECLARE cid uuid;
BEGIN
  FOR cid IN SELECT id FROM public.companies WHERE name LIKE 'ACC-T34-%'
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
END $$;
`);

const companyId = randomUUID();
const branchId = randomUUID();
const sessionId = randomUUID();
const managerId = randomUUID();
const pin = '246810';
psql(`
INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change_token_new, email_change
) VALUES (
  '00000000-0000-0000-0000-000000000000', '${managerId}',
  'authenticated', 'authenticated', 'acc-t34-${Date.now()}@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now(), '', '', '', ''
);
INSERT INTO public.companies (id, owner_id, name)
VALUES ('${companyId}', '${managerId}', 'ACC-T34-LOAD');
INSERT INTO public.branches (company_id, id, name, latitude, longitude, location_required)
VALUES ('${companyId}', '${branchId}', 'Load', 30.0444, 31.2357, false);
INSERT INTO public.schedule_versions (company_id, active_dates, week_pattern, timezone) VALUES (
  '${companyId}', daterange('2026-01-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
);
INSERT INTO public.sessions (company_id, id, branch_id, validity, state)
VALUES ('${companyId}', '${sessionId}', '${branchId}', tstzrange(now() - interval '1 hour', now() + interval '12 hours', '[)'), 'active');
INSERT INTO public.policy_versions (company_id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng)
VALUES ('${companyId}', '${branchId}', '${sessionId}', 1, false, false, 30.0444, 31.2357);
`);

const codes = [];
for (let i = 1; i <= 100; i += 1) {
  const empId = randomUUID();
  const asgId = randomUUID();
  const code = `34${String(i).padStart(4, '0')}`;
  codes.push(code);
  psql(`
    INSERT INTO public.employees (company_id, id, employee_code, name)
    VALUES ('${companyId}', '${empId}', '${code}', 'Load Emp');
    INSERT INTO public.employee_secrets (company_id, employee_id, pin_hash, credential_version)
    VALUES ('${companyId}', '${empId}', extensions.crypt('${pin}', extensions.gen_salt('bf')), 1);
    INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
    VALUES ('${companyId}', '${asgId}', '${empId}', '${branchId}', daterange('2026-01-01', NULL, '[)'), 'hire');
  `);
}

async function punch(code) {
  const requestId = randomUUID();
  const started = Date.now();
  const prep = await jsonFetch(`${API}/functions/v1/prepare-punch`, {
    method: 'POST',
    headers,
    body: { request_id: requestId, employee_code: code, pin, action: 'IN' },
  });
  const rec = prep.data?.challenge
    ? await jsonFetch(`${API}/functions/v1/record-punch`, {
        method: 'POST',
        headers,
        body: { request_id: requestId, challenge: prep.data.challenge },
      })
    : { status: 0, data: null };
  let accepted = rec.data?.accepted === true;
  let punchId = rec.data?.punch_id ?? null;
  let recovered = false;
  let recoverError = null;
  if (!accepted) {
    const recov = await jsonFetch(`${API}/functions/v1/prepare-punch`, {
      method: 'POST',
      headers,
      body: {
        request_id: requestId,
        employee_code: code,
        pin,
        action: 'IN',
        recover: true,
      },
    });
    recovered = recov.data?.accepted === true || Boolean(recov.data?.punch_id);
    recoverError = recov.data?.error ?? null;
    if (recovered) {
      accepted = true;
      punchId = recov.data?.punch_id ?? punchId;
    }
  }
  return {
    ms: Date.now() - started,
    accepted,
    recovered,
    prepareStatus: prep.status,
    prepareError: prep.data?.error ?? null,
    prepareOk: prep.data?.ok === true,
    hasChallenge: typeof prep.data?.challenge === 'string',
    recordStatus: rec.status,
    recoverError,
    error: rec.data?.error ?? prep.data?.error ?? recoverError,
    punchId,
  };
}

const sequential = [];
const journeyStart = Date.now();
for (let i = 0; i < 100; i += 1) {
  sequential.push(await punch(codes[i]));
  if (i < 99) {
    await new Promise((resolve) => setTimeout(resolve, 6000));
  }
}
const sequentialMs = sequential.map((item) => item.ms);
const sequentialPunches = psql(`SELECT count(*) FROM public.punches WHERE company_id = '${companyId}';`);
const sequentialFailedSaved = sequential
  .map((item, index) => ({ item, index }))
  .filter(({ item }) => !item.accepted)
  .map(({ index }) => {
    const saved = psql(`
      SELECT count(*) FROM public.punches p
      JOIN public.employees e ON e.id = p.employee_id
      WHERE p.company_id = '${companyId}' AND e.employee_code = '${codes[index]}';
    `);
    return saved === '1';
  });
console.error(JSON.stringify({
  sequentialAccepted: sequential.filter((item) => item.accepted).length,
  sequentialRecovered: sequential.filter((item) => item.recovered).length,
  sequentialFailed: sequential.filter((item) => !item.accepted).length,
  sequentialPersisted: sequentialPunches,
  sequentialFailedButSaved: sequentialFailedSaved.filter(Boolean).length,
  sequentialP50: percentile(sequentialMs, 50),
  sequentialP95: percentile(sequentialMs, 95),
  sequentialP99: percentile(sequentialMs, 99),
  sequentialJourneyMs: Date.now() - journeyStart,
}));
const burstCodes = codes.slice(0, 20);
for (const code of burstCodes) {
  psql(`
    DELETE FROM public.location_evidence WHERE attempt_id IN (
      SELECT a.id FROM public.punch_attempts a JOIN public.employees e ON e.id = a.employee_id WHERE e.employee_code = '${code}'
    );
    DELETE FROM public.intervals WHERE employee_id IN (SELECT id FROM public.employees WHERE employee_code = '${code}');
    DELETE FROM public.reviews WHERE shift_id IN (
      SELECT s.id FROM public.shift_instances s JOIN public.employees e ON e.id = s.employee_id WHERE e.employee_code = '${code}'
    );
    DELETE FROM public.operational_days WHERE employee_id IN (SELECT id FROM public.employees WHERE employee_code = '${code}');
    DELETE FROM public.alerts WHERE company_id = '${companyId}' AND branch_id = '${branchId}';
    DELETE FROM public.punches WHERE employee_id IN (SELECT id FROM public.employees WHERE employee_code = '${code}');
    DELETE FROM public.punch_attempts WHERE employee_id IN (SELECT id FROM public.employees WHERE employee_code = '${code}');
  `);
}
const burstStart = Date.now();
const burst = await Promise.all(burstCodes.map((code) => punch(code)));
const burstMs = Date.now() - burstStart;
const punchCount = psql(`SELECT count(*) FROM public.punches WHERE company_id = '${companyId}';`);
const quota = await jsonFetch(`${API}/functions/v1/record-punch`, {
  method: 'POST',
  headers: { ...headers, apikey: 'quota-exhausted', Authorization: 'Bearer quota-exhausted' },
  body: { request_id: randomUUID(), challenge: 'invalid' },
});

console.log(JSON.stringify({
  employees: 100,
  sequentialAccepted: sequential.filter((item) => item.accepted).length,
  sequentialRecovered: sequential.filter((item) => item.recovered).length,
  sequentialFailed: sequential.filter((item) => !item.accepted).length,
  sequentialPersisted: sequentialPunches,
  sequentialFailedButSaved: sequentialFailedSaved.filter(Boolean).length,
  sequentialRecordStatuses: sequential.filter((item) => !item.accepted).map((item) => item.recordStatus),
  sequentialPrepareStatuses: sequential.filter((item) => !item.accepted).map((item) => item.prepareStatus),
  sequentialPrepareErrors: [...new Set(sequential.filter((item) => item.prepareError).map((item) => item.prepareError))],
  sequentialRecoverErrors: [...new Set(sequential.filter((item) => item.recoverError).map((item) => item.recoverError))],
  sequentialMissingChallenge: sequential.filter((item) => !item.hasChallenge).length,
  sequentialErrors: [...new Set(sequential.filter((item) => item.error).map((item) => item.error))],
  sequentialP50: percentile(sequentialMs, 50),
  sequentialP95: percentile(sequentialMs, 95),
  sequentialP99: percentile(sequentialMs, 99),
  sequentialJourneyMs: Date.now() - journeyStart,
  burstAccepted: burst.filter((item) => item.accepted).length,
  burstFailed: burst.filter((item) => !item.accepted).length,
  burstP50: percentile(burst.map((item) => item.ms), 50),
  burstP95: percentile(burst.map((item) => item.ms), 95),
  burstP99: percentile(burst.map((item) => item.ms), 99),
  burstJourneyMs: burstMs,
  persistedPunches: punchCount,
  quotaStatus: quota.status,
  quotaAccepted: quota.data?.accepted === true,
}, null, 2));
