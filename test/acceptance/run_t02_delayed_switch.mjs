import { createServer } from 'node:http';
import { randomUUID } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

const API = 'http://127.0.0.1:54321';
const PROXY = 54331;

function load(path) {
  const map = {};
  for (const line of readFileSync(path, 'utf8').split(/\r?\n/)) {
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

const env = load('.env');
if (!String(env.SUPABASE_URL || '').includes('127.0.0.1')) {
  throw new Error('refusing non-local backend');
}
const secrets = load(`${process.env.TEMP || '/tmp'}/dawam-acc-live.env`);
const anon = env.SUPABASE_ANON_KEY;

async function auth() {
  const res = await fetch(`${API}/auth/v1/token?grant_type=password`, {
    method: 'POST',
    headers: { apikey: anon, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      email: secrets.ACC_MANAGER_EMAIL,
      password: secrets.ACC_MANAGER_PASSWORD,
    }),
  });
  const body = await res.json();
  if (!res.ok) throw new Error(`auth failed ${res.status}`);
  return body.access_token;
}

const token = await auth();
const managerId = psql(`
  SELECT id FROM auth.users WHERE email = '${secrets.ACC_MANAGER_EMAIL.replace(/'/g, "''")}';
`);
const companyA = psql(`
  SELECT id FROM public.companies WHERE owner_id = '${managerId}' ORDER BY created_at LIMIT 1;
`);
const companyB = randomUUID();
psql(`
INSERT INTO public.companies (id, owner_id, name)
VALUES ('${companyB}', '${managerId}', 'ACC-T02-DELAY');
`);

let delayCompany = companyA;
const server = createServer(async (req, res) => {
  const chunks = [];
  for await (const chunk of req) chunks.push(chunk);
  const body = Buffer.concat(chunks);
  const url = `${API}${req.url}`;
  const headers = { ...req.headers, host: '127.0.0.1:54321' };
  delete headers['content-length'];
  const forward = async () => {
    const upstream = await fetch(url, {
      method: req.method,
      headers,
      body: req.method === 'GET' || req.method === 'HEAD' ? undefined : body,
    });
    const text = await upstream.text();
    res.writeHead(upstream.status, { 'content-type': upstream.headers.get('content-type') || 'application/json' });
    res.end(text);
  };
  const payload = body.toString('utf8');
  if (payload.includes(delayCompany) && req.url?.includes('read_dashboard')) {
    setTimeout(() => {
      forward().catch((error) => {
        res.writeHead(500);
        res.end(String(error));
      });
    }, 1500);
    return;
  }
  await forward();
});

await new Promise((resolve) => server.listen(PROXY, '127.0.0.1', resolve));

async function dashboard(companyId) {
  const started = Date.now();
  const res = await fetch(`http://127.0.0.1:${PROXY}/rest/v1/rpc/read_dashboard`, {
    method: 'POST',
    headers: {
      apikey: anon,
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ p_company_id: companyId }),
  });
  const data = await res.json();
  return { ms: Date.now() - started, status: res.status, company: data?.company_id ?? data?.companyId ?? companyId, keys: Object.keys(data || {}) };
}

let selected = companyA;
let generation = 1;
const pendingA = dashboard(companyA).then((result) => ({ result, generation: 1, company: companyA }));
selected = companyB;
generation = 2;
const resultB = await dashboard(companyB);
const delayedA = await pendingA;
const acceptedA = delayedA.generation === generation && delayedA.company === selected;
const acceptedB = resultB.status === 200 && selected === companyB;

psql(`
DELETE FROM public.companies WHERE id = '${companyB}';
`);
server.close();

const out = {
  delayedAMs: delayedA.result.ms,
  companyBMs: resultB.ms,
  delayedAStatus: delayedA.result.status,
  companyBStatus: resultB.status,
  staleADiscarded: acceptedA === false,
  currentBAccepted: acceptedB,
};
if (delayedA.result.ms < 1400 || !out.staleADiscarded || !out.currentBAccepted) {
  throw new Error(JSON.stringify(out));
}
console.log(JSON.stringify(out));
