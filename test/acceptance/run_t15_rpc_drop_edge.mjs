import { randomUUID } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { readFileSync, statSync, writeFileSync, unlinkSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const API = 'http://127.0.0.1:54321';
const FN_PORT = 54336;
const NETWORK = 'supabase_network_dawam_app';
const PROXY_NAME = 'dawam-t15-proxy';
const FN_NAME = 'dawam-t15-edge';

function wslOutput(args) {
  const result = spawnSync('wsl', ['--exec', ...args], { encoding: 'utf8' });
  return {
    status: result.status,
    stdout: (result.stdout || '').trim(),
    stderr: (result.stderr || '').trim(),
  };
}

function mountSource(relative, kind) {
  const source = fileURLToPath(new URL(relative, import.meta.url));
  const stat = statSync(source);
  if (!(kind === 'file' ? stat.isFile() : stat.isDirectory())) {
    throw new Error(`Invalid T15 ${kind}: ${relative}`);
  }
  const converted = wslOutput(['wslpath', '-a', '-u', source]);
  if (converted.status !== 0 || !converted.stdout.startsWith('/') || /[,\r\n]/.test(converted.stdout)) {
    throw new Error(`Unable to resolve WSL bind source for ${relative}`);
  }
  const canonical = wslOutput(['readlink', '-f', converted.stdout]);
  const path = canonical.status === 0 && canonical.stdout.startsWith('/') ? canonical.stdout : converted.stdout;
  if (/[,\r\n]/.test(path) || path.includes('/Desktop/dawam_app')) {
    throw new Error(`T15 bind source resolved outside the retained clone for ${relative}`);
  }
  const exists = wslOutput(['test', kind === 'file' ? '-f' : '-d', path]);
  if (exists.status !== 0) {
    throw new Error(`WSL bind source is missing for ${relative}`);
  }
  return path;
}

function wslEnvFile(windowsPath) {
  const dest = '/tmp/dawam-t15-edge.env';
  const copied = spawnSync('wsl', ['--exec', 'bash', '-c', `umask 077; cat > '${dest}'`], {
    input: readFileSync(windowsPath),
  });
  if (copied.status !== 0) {
    throw new Error('Unable to stage the T15 env file inside WSL');
  }
  return dest;
}

function envFile() {
  const text = readFileSync(new URL('../../.env', import.meta.url), 'utf8');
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

function localServiceKey() {
  const inspect = spawnSync(
    'wsl',
    [
      'docker',
      'inspect',
      'supabase_edge_runtime_dawam_app',
      '--format',
      '{{range .Config.Env}}{{println .}}{{end}}',
    ],
    { encoding: 'utf8' },
  );
  if (inspect.status !== 0) {
    throw new Error('local edge runtime inspect failed');
  }
  for (const line of (inspect.stdout || '').split(/\r?\n/)) {
    if (line.startsWith('SUPABASE_SERVICE_ROLE_KEY=')) {
      return line.slice('SUPABASE_SERVICE_ROLE_KEY='.length);
    }
  }
  throw new Error('local service role key missing from edge runtime');
}

function cleanup() {
  spawnSync('wsl', ['docker', 'rm', '-f', FN_NAME, PROXY_NAME], { encoding: 'utf8' });
  spawnSync('wsl', ['--exec', 'rm', '-f', '/tmp/dawam-t15-edge.env'], { encoding: 'utf8' });
}

const env = envFile();
const secrets = secretsFile();
const ids = JSON.parse(readFileSync(new URL('./live_ids.json', import.meta.url), 'utf8'));
const proxySource = mountSource('./t15_rpc_drop_proxy.mjs', 'file');
const functionSource = mountSource('../../supabase/functions/record-punch', 'directory');
const headers = {
  apikey: env.SUPABASE_ANON_KEY,
  Authorization: `Bearer ${env.SUPABASE_ANON_KEY}`,
  'Content-Type': 'application/json',
};

cleanup();
const proxyStart = spawnSync(
  'wsl',
  [
    'docker',
    'run',
    '-d',
    '--name',
    PROXY_NAME,
    '--network',
    NETWORK,
    '--mount',
    `type=bind,src=${proxySource},dst=/proxy.mjs,readonly`,
    'node:20-alpine',
    'node',
    '/proxy.mjs',
  ],
  { encoding: 'utf8' },
);
if (proxyStart.status !== 0) {
  throw new Error(proxyStart.stderr || proxyStart.stdout || 'drop proxy start failed');
}

const serviceKey = localServiceKey();
const envFilePath = `${process.env.TEMP || '/tmp'}\\dawam-t15-edge.env`;
writeFileSync(
  envFilePath,
  `SUPABASE_URL=http://${PROXY_NAME}:54333\nSUPABASE_SERVICE_ROLE_KEY=${serviceKey}\n`,
);
const envWsl = wslEnvFile(envFilePath);

const started = spawnSync(
  'wsl',
  [
    'docker',
    'run',
    '-d',
    '--name',
    FN_NAME,
    '--network',
    NETWORK,
    '-p',
    `${FN_PORT}:8000`,
    '--env-file',
    envWsl,
    '--mount',
    `type=bind,src=${functionSource},dst=/fn`,
    'denoland/deno:2.1.4',
    'deno',
    'run',
    '--allow-net',
    '--allow-env',
    '/fn/index.ts',
  ],
  { encoding: 'utf8' },
);
if (started.status !== 0) {
  cleanup();
  throw new Error(started.stderr || started.stdout || 'isolated function start failed');
}

let ready = false;
for (let i = 0; i < 40; i++) {
  try {
    const ping = await fetch(`http://127.0.0.1:${FN_PORT}`, { method: 'OPTIONS' });
    if (ping.ok || ping.status === 405 || ping.status === 200) {
      ready = true;
      break;
    }
  } catch {
    // still starting
  }
  await new Promise((resolve) => setTimeout(resolve, 500));
}
if (!ready) {
  cleanup();
  throw new Error('isolated record-punch did not start');
}

async function closeOpenShift() {
  const open = psql(
    `SELECT count(*) FROM public.intervals i JOIN public.employees e ON e.id = i.employee_id WHERE e.employee_code = '${ids.empT15ArCode}' AND i.state = 'open';`,
  );
  if (open === '0') return;
  const outId = randomUUID();
  const prepOut = await jsonFetch(`${API}/functions/v1/prepare-punch`, {
    method: 'POST',
    headers,
    body: {
      request_id: outId,
      employee_code: ids.empT15ArCode,
      pin: secrets.ACC_EMPLOYEE_PIN,
      action: 'OUT',
    },
  });
  if (prepOut.status !== 200 || !prepOut.data?.challenge) {
    throw new Error(
      `open-shift checkout prepare failed status=${prepOut.status} error=${prepOut.data?.error ?? 'none'}`,
    );
  }
  const recOut = await jsonFetch(`${API}/functions/v1/record-punch`, {
    method: 'POST',
    headers,
    body: {
      request_id: outId,
      challenge: prepOut.data.challenge,
      location: {
        lat: 30.0444,
        lng: 31.2357,
        accuracy_m: 8,
        measured_at: new Date().toISOString(),
      },
    },
  });
  if (recOut.status !== 200 || recOut.data?.accepted !== true) {
    throw new Error(`open-shift checkout record failed status=${recOut.status}`);
  }
}

const requestId = randomUUID();
try {
  await closeOpenShift();
  const before = psql(
    `SELECT count(*) FROM public.punches p JOIN public.employees e ON e.id = p.employee_id WHERE e.employee_code = '${ids.empT15ArCode}';`,
  );
  const prep = await jsonFetch(`${API}/functions/v1/prepare-punch`, {
    method: 'POST',
    headers,
    body: {
      request_id: requestId,
      employee_code: ids.empT15ArCode,
      pin: secrets.ACC_EMPLOYEE_PIN,
      action: 'IN',
    },
  });
  if (prep.status !== 200 || !prep.data?.challenge) {
    throw new Error(`prepare failed status=${prep.status} error=${prep.data?.error ?? 'none'}`);
  }
  spawnSync('wsl', ['docker', 'exec', PROXY_NAME, 'touch', '/tmp/dawam-t15-drop.arm'], {
    encoding: 'utf8',
  });
  let dropped;
  try {
    dropped = await jsonFetch(`http://127.0.0.1:${FN_PORT}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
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
  } catch (error) {
    dropped = { status: 0, data: { error: String(error) } };
  }
  spawnSync('wsl', ['docker', 'exec', PROXY_NAME, 'rm', '-f', '/tmp/dawam-t15-drop.arm'], {
    encoding: 'utf8',
  });
  const recover = await jsonFetch(`${API}/functions/v1/prepare-punch`, {
    method: 'POST',
    headers,
    body: {
      request_id: requestId,
      employee_code: ids.empT15ArCode,
      pin: secrets.ACC_EMPLOYEE_PIN,
      action: 'IN',
      recover: true,
    },
  });
  const after = psql(
    `SELECT count(*) FROM public.punches p JOIN public.employees e ON e.id = p.employee_id WHERE e.employee_code = '${ids.empT15ArCode}';`,
  );
  const saved = psql(
    `SELECT p.id::text || '|' || p.occurred_at::text FROM public.punches p JOIN public.punch_attempts a ON a.id = p.attempt_id WHERE a.request_id = '${requestId}';`,
  );
  const [savedId, savedAt] = saved.split('|');
  const recoveredId = recover.data?.punch_id ?? recover.data?.receipt?.punch_id ?? null;
  const recoveredAt = recover.data?.occurred_at ?? recover.data?.receipt?.occurred_at ?? null;
  const out = {
    functionStatus: dropped.status,
    unknown: dropped.data?.unknown === true || dropped.data?.error === 'unknown_outcome',
    recoverSameReceipt: recoveredId === savedId,
    recoverSameTime:
      recoveredAt === savedAt ||
      String(recoveredAt) === String(savedAt) ||
      Date.parse(recoveredAt) === Date.parse(savedAt),
    oneRow: Number(after) === Number(before) + 1,
  };
  if (
    dropped.status !== 503 ||
    !out.unknown ||
    !out.recoverSameReceipt ||
    !out.recoverSameTime ||
    !out.oneRow
  ) {
    const logs = spawnSync('wsl', ['docker', 'logs', '--tail', '30', FN_NAME], {
      encoding: 'utf8',
    });
    throw new Error(
      JSON.stringify({
        ...out,
        recoverStatus: recover.status,
        recoverError: recover.data?.error ?? null,
        punchSaved: Boolean(savedId),
        functionLog: `${logs.stdout || ''} ${logs.stderr || ''}`.slice(0, 400),
      }),
    );
  }
  console.log(JSON.stringify(out));
} finally {
  cleanup();
  try {
    unlinkSync(envFilePath);
  } catch {
    // temp env already gone
  }
}
