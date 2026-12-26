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
  readFileSync(`${process.env.TEMP}\\dawam-acc-live.env`, 'utf8')
    .split(/\r?\n/)
    .filter((line) => line.includes('='))
    .map((line) => {
      const i = line.indexOf('=');
      return [line.slice(0, i), line.slice(i + 1)];
    }),
);
const headers = {
  apikey: env.SUPABASE_ANON_KEY,
  Authorization: `Bearer ${env.SUPABASE_ANON_KEY}`,
  'Content-Type': 'application/json',
};

async function recover(requestId, code, action) {
  return jsonFetch(`${API}/functions/v1/prepare-punch`, {
    method: 'POST',
    headers,
    body: {
      request_id: requestId,
      employee_code: code,
      pin: secrets.ACC_EMPLOYEE_PIN,
      action,
      recover: true,
    },
  });
}

const outCode = ids.empOutEnCode;
const expiredId = randomUUID();
const expiredPrep = await jsonFetch(`${API}/functions/v1/prepare-punch`, {
  method: 'POST',
  headers,
  body: {
    request_id: expiredId,
    employee_code: outCode,
    pin: secrets.ACC_EMPLOYEE_PIN,
    action: 'OUT',
  },
});
psql(`UPDATE private.punch_challenges SET expires_at = now() - interval '1 second' WHERE request_id = '${expiredId}';`);
const expiredRecord = await jsonFetch(`${API}/functions/v1/record-punch`, {
  method: 'POST',
  headers,
  body: {
    request_id: expiredId,
    challenge: expiredPrep.data?.challenge,
    location: {
      lat: 30.0444,
      lng: 31.2357,
      accuracy_m: 8,
      measured_at: new Date().toISOString(),
    },
  },
});
const expiredRecover = await recover(expiredId, outCode, 'OUT');
const expiredRetryPrep = await jsonFetch(`${API}/functions/v1/prepare-punch`, {
  method: 'POST',
  headers,
  body: {
    request_id: expiredId,
    employee_code: outCode,
    pin: secrets.ACC_EMPLOYEE_PIN,
    action: 'OUT',
  },
});
const expiredRetry = await jsonFetch(`${API}/functions/v1/record-punch`, {
  method: 'POST',
  headers,
  body: {
    request_id: expiredId,
    challenge: expiredRetryPrep.data?.challenge,
    location: {
      lat: 30.0444,
      lng: 31.2357,
      accuracy_m: 8,
      measured_at: new Date().toISOString(),
    },
  },
});
const expiredCount = psql(
  `SELECT count(*) FROM public.punches p JOIN public.employees e ON e.id = p.employee_id WHERE e.employee_code = '${outCode}' AND p.action = 'OUT';`,
);

console.log(JSON.stringify({
  expiredPrepare: expiredPrep.data?.ok === true,
  expiredRecord: expiredRecord.data?.error,
  expiredRecover: expiredRecover.data?.error ?? null,
  expiredCompletedOnce: expiredRetry.data?.accepted === true,
  expiredOutCount: expiredCount,
}, null, 2));
