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

async function recover(requestId, code, action, pin = secrets.ACC_EMPLOYEE_PIN) {
  return jsonFetch(`${API}/functions/v1/prepare-punch`, {
    method: 'POST',
    headers,
    body: {
      request_id: requestId,
      employee_code: code,
      pin,
      action,
      recover: true,
    },
  });
}

const openCode = ids.empOpenCode;
const requestId = randomUUID();
const prep = await jsonFetch(`${API}/functions/v1/prepare-punch`, {
  method: 'POST',
  headers,
  body: {
    request_id: requestId,
    employee_code: openCode,
    pin: secrets.ACC_EMPLOYEE_PIN,
    action: 'IN',
  },
});
const rec = await jsonFetch(`${API}/functions/v1/record-punch`, {
  method: 'POST',
  headers,
  body: { request_id: requestId, challenge: prep.data?.challenge },
});
const punchId = rec.data?.punch_id;
const occurred = rec.data?.occurred_at;
const cooldownBefore = psql(
  `SELECT private.last_success_at(e.company_id, e.id) FROM public.employees e WHERE e.employee_code = '${openCode}';`,
);

const same = await recover(requestId, openCode, 'IN');
const secondClient = await recover(requestId, openCode, 'IN');
const wrongAction = await recover(requestId, openCode, 'OUT');
const wrongPin = await recover(requestId, openCode, 'IN', '000000');
const wrongEmployee = await recover(requestId, ids.empInCode, 'IN');
const missing = await recover(randomUUID(), openCode, 'IN');
const count = psql(
  `SELECT count(*) FROM public.punches p JOIN public.employees e ON e.id = p.employee_id WHERE e.employee_code = '${openCode}';`,
);
const cooldownAfter = psql(
  `SELECT private.last_success_at(e.company_id, e.id) FROM public.employees e WHERE e.employee_code = '${openCode}';`,
);

const uncommittedId = randomUUID();
const uncommittedPrep = await jsonFetch(`${API}/functions/v1/prepare-punch`, {
  method: 'POST',
  headers,
  body: {
    request_id: uncommittedId,
    employee_code: ids.empInCode,
    pin: secrets.ACC_EMPLOYEE_PIN,
    action: 'IN',
  },
});
const uncommittedRecover = await recover(uncommittedId, ids.empInCode, 'IN');
const complete = await jsonFetch(`${API}/functions/v1/record-punch`, {
  method: 'POST',
  headers,
  body: {
    request_id: uncommittedId,
    challenge: uncommittedPrep.data?.challenge,
    location: {
      lat: 30.0444,
      lng: 31.2357,
      accuracy_m: 8,
      measured_at: new Date().toISOString(),
    },
  },
});
const completeAgain = await recover(uncommittedId, ids.empInCode, 'IN');
const inCount = psql(
  `SELECT count(*) FROM public.punches p JOIN public.employees e ON e.id = p.employee_id WHERE e.employee_code = '${ids.empInCode}';`,
);

console.log(
  JSON.stringify(
    {
      committed: rec.data?.accepted === true,
      recoverSamePunch: same.data?.punch_id === punchId || same.data?.receipt?.punch_id === punchId,
      recoverSameTime: (same.data?.occurred_at ?? same.data?.receipt?.occurred_at) === occurred,
      wrongAction: wrongAction.data?.error,
      wrongPin: wrongPin.data?.error,
      wrongEmployee: wrongEmployee.data?.error,
      missing: missing.data?.error,
      secondClientSame: (secondClient.data?.punch_id ?? secondClient.data?.receipt?.punch_id) === punchId,
      secondClientError: secondClient.data?.error ?? null,
      punches: count,
      cooldownUnchanged: cooldownBefore === cooldownAfter && cooldownBefore !== '',
      uncommittedRecover: uncommittedRecover.data?.error ?? null,
      completedOnce: complete.data?.accepted === true,
      completeAgainSame:
        (completeAgain.data?.punch_id ?? completeAgain.data?.receipt?.punch_id) === complete.data?.punch_id,
      inCount,
    },
    null,
    2,
  ),
);
