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

const ids = JSON.parse(readFileSync('test/acceptance/live_ids.json', 'utf8'));
const env = envFile();
const secrets = Object.fromEntries(
  readFileSync(process.env.TEMP + '\\dawam-acc-live.env', 'utf8')
    .split(/\r?\n/)
    .filter((line) => line.includes('='))
    .map((line) => {
      const i = line.indexOf('=');
      return [line.slice(0, i), line.slice(i + 1)];
    }),
);
const anon = env.SUPABASE_ANON_KEY;
const headers = { apikey: anon, Authorization: `Bearer ${anon}`, 'Content-Type': 'application/json' };
const requestId = randomUUID();
const before = psql(
  `SELECT count(*) FROM public.punches p JOIN public.employees e ON e.id = p.employee_id WHERE e.employee_code = '${ids.empT15Code}';`,
);
if (before !== '0') {
  throw new Error('T15 fixture already has a punch');
}

const prep = await jsonFetch(`${API}/functions/v1/prepare-punch`, {
  method: 'POST',
  headers,
  body: {
    request_id: requestId,
    employee_code: ids.empT15Code,
    pin: secrets.ACC_EMPLOYEE_PIN,
    action: 'IN',
  },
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
const afterCommit = psql(
  `SELECT count(*) FROM public.punches p JOIN public.employees e ON e.id = p.employee_id WHERE e.employee_code = '${ids.empT15Code}';`,
);
const cooldownBefore = psql(
  `SELECT private.last_success_at(e.company_id, e.id) FROM public.employees e WHERE e.employee_code = '${ids.empT15Code}';`,
);
const recover = await jsonFetch(`${API}/functions/v1/prepare-punch`, {
  method: 'POST',
  headers,
  body: {
    request_id: requestId,
    employee_code: ids.empT15Code,
    pin: secrets.ACC_EMPLOYEE_PIN,
    action: 'IN',
    recover: true,
  },
});
const afterRecover = psql(
  `SELECT count(*) FROM public.punches p JOIN public.employees e ON e.id = p.employee_id WHERE e.employee_code = '${ids.empT15Code}';`,
);
const cooldownAfter = psql(
  `SELECT private.last_success_at(e.company_id, e.id) FROM public.employees e WHERE e.employee_code = '${ids.empT15Code}';`,
);
const receiptId = rec.data?.punch_id ?? rec.data?.receipt?.punch_id ?? null;
const recoveredId =
  recover.data?.punch_id ?? recover.data?.receipt?.punch_id ?? recover.data?.receipt?.id ?? null;

console.log(
  JSON.stringify(
    {
      prepareStatus: prep.status,
      recordStatus: rec.status,
      recordAccepted: rec.data?.accepted === true,
      punchesAfterCommit: afterCommit,
      recoverStatus: recover.status,
      recoveredSamePunch: Boolean(receiptId) && receiptId === recoveredId,
      punchesAfterRecover: afterRecover,
      cooldownUnchanged: cooldownBefore === cooldownAfter && cooldownBefore !== '',
    },
    null,
    2,
  ),
);
