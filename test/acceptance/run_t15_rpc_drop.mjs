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

function secretsFile() {
  const text = readFileSync(`${process.env.TEMP || '/tmp'}/dawam-acc-live.env`, 'utf8');
  const map = {};
  for (const line of text.split(/\r?\n/)) {
    const i = line.indexOf('=');
    if (i > 0) map[line.slice(0, i)] = line.slice(i + 1);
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

const env = envFile();
const secrets = secretsFile();
const ids = JSON.parse(readFileSync('test/acceptance/live_ids.json', 'utf8'));
const headers = {
  apikey: env.SUPABASE_ANON_KEY,
  Authorization: `Bearer ${env.SUPABASE_ANON_KEY}`,
  'Content-Type': 'application/json',
};
const requestId = randomUUID();
const before = psql(
  `SELECT count(*) FROM public.punches p JOIN public.employees e ON e.id = p.employee_id WHERE e.employee_code = '${ids.empQuietCode}';`,
);
const prep = await jsonFetch(`${API}/functions/v1/prepare-punch`, {
  method: 'POST',
  headers,
  body: {
    request_id: requestId,
    employee_code: ids.empQuietCode,
    pin: secrets.ACC_EMPLOYEE_PIN,
    action: 'IN',
  },
});
if (prep.status !== 200 || !prep.data?.challenge) {
  throw new Error('prepare failed');
}
const committed = psql(`
SELECT public.employee_record_punch(
  '${requestId}'::uuid,
  '${String(prep.data.challenge).replace(/'/g, "''")}',
  NULL,
  30.0444,
  31.2357,
  8,
  now()
)::text;
`);
const saved = JSON.parse(committed);
if (saved.ok !== true || !saved.punch_id) {
  throw new Error('rpc save failed');
}
const retry = await jsonFetch(`${API}/functions/v1/record-punch`, {
  method: 'POST',
  headers,
  body: {
    request_id: requestId,
    challenge: prep.data.challenge,
    location: {
      lat: 30.0444,
      lng: 31.2357,
      accuracy_m: 8,
      measured_at: new Date().toISOString(),
    },
  },
});
const recover = await jsonFetch(`${API}/functions/v1/prepare-punch`, {
  method: 'POST',
  headers,
  body: {
    request_id: requestId,
    employee_code: ids.empQuietCode,
    pin: secrets.ACC_EMPLOYEE_PIN,
    action: 'IN',
    recover: true,
  },
});
const after = psql(
  `SELECT count(*) FROM public.punches p JOIN public.employees e ON e.id = p.employee_id WHERE e.employee_code = '${ids.empQuietCode}';`,
);
const recoveredId = recover.data?.punch_id ?? recover.data?.receipt?.punch_id ?? null;
const recoveredAt = recover.data?.occurred_at ?? recover.data?.receipt?.occurred_at ?? null;
const retryId = retry.data?.punch_id ?? retry.data?.receipt?.punch_id ?? null;
console.log(
  JSON.stringify({
    rpcSaved: true,
    functionRetryStatus: retry.status,
    functionRetryError: retry.data?.error ?? null,
    functionRetrySame: retryId === saved.punch_id,
    recoverStatus: recover.status,
    recoverSameReceipt: recoveredId === saved.punch_id,
    recoverSameTime: recoveredAt === saved.occurred_at,
    punchesBefore: before,
    punchesAfter: after,
    oneRow: Number(after) === Number(before) + 1,
  }),
);
if (recoveredId !== saved.punch_id || recoveredAt !== saved.occurred_at || Number(after) !== Number(before) + 1) {
  throw new Error('rpc drop recovery failed');
}
