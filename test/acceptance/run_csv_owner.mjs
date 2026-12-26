import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';

const API = 'http://127.0.0.1:54321';

function load(path) {
  const map = {};
  for (const line of readFileSync(path, 'utf8').split(/\r?\n/)) {
    const i = line.indexOf('=');
    if (i > 0) map[line.slice(0, i)] = line.slice(i + 1);
  }
  return map;
}

const env = load('.env');
if (!String(env.SUPABASE_URL || '').includes('127.0.0.1')) {
  throw new Error('refusing non-local backend');
}
const secrets = load(`${process.env.TEMP || '/tmp'}/dawam-acc-live.env`);
const anon = env.SUPABASE_ANON_KEY;
if (!anon || !secrets.ACC_MANAGER_EMAIL || !secrets.ACC_MANAGER_PASSWORD) {
  throw new Error('missing local acceptance credentials');
}

async function auth(email, password) {
  const res = await fetch(`${API}/auth/v1/token?grant_type=password`, {
    method: 'POST',
    headers: { apikey: anon, 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password }),
  });
  const body = await res.json();
  if (!res.ok) throw new Error(`auth failed ${res.status}`);
  return body.access_token;
}

async function rpc(token, name, payload) {
  const res = await fetch(`${API}/rest/v1/rpc/${name}`, {
    method: 'POST',
    headers: {
      apikey: anon,
      Authorization: token ? `Bearer ${token}` : `Bearer ${anon}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(payload),
  });
  const text = await res.text();
  return { status: res.status, text };
}

const ids = JSON.parse(readFileSync('test/acceptance/live_ids.json', 'utf8'));
const token = await auth(secrets.ACC_MANAGER_EMAIL, secrets.ACC_MANAGER_PASSWORD);
const refreshed = await rpc(token, 'refresh_report', {
  p_company_id: ids.companyId,
  p_report_type: 'summary',
  p_filters: {},
  p_request_id: randomUUID(),
});
if (refreshed.status !== 200) {
  throw new Error(`refresh failed ${refreshed.status}`);
}
const run = JSON.parse(refreshed.text);
if (run.ok === false || !run.run_id) {
  throw new Error('refresh did not store a run');
}
const exported = await rpc(token, 'export_csv', {
  p_company_id: ids.companyId,
  p_run_id: run.run_id,
  p_filters: {},
});
if (exported.status !== 200) {
  throw new Error(`owner export failed ${exported.status} ${exported.text.slice(0, 80)}`);
}
const csv = JSON.parse(exported.text);
if (typeof csv !== 'string' || !csv.startsWith('\uFEFF')) {
  throw new Error('owner export missing BOM');
}
const mismatch = await rpc(token, 'export_csv', {
  p_company_id: ids.companyId,
  p_run_id: run.run_id,
  p_filters: { status: 'absent' },
});
if (mismatch.status < 400) {
  throw new Error('filter mismatch was accepted');
}
const anonExport = await rpc(null, 'export_csv', {
  p_company_id: ids.companyId,
  p_run_id: run.run_id,
  p_filters: {},
});
if (anonExport.status < 400) {
  throw new Error('anonymous export was accepted');
}
console.log('CSV_OWNER_OK');
