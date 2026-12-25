import { createServer } from 'node:http';
import { spawnSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';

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

const punchesBefore = psql('SELECT count(*) FROM public.punches;');
const requestId = randomUUID();

const server = createServer((req, res) => {
  res.writeHead(429, {
    'content-type': 'application/json',
    'retry-after': '60',
  });
  res.end(JSON.stringify({
    message: 'Too Many Requests',
    error: 'quota_exceeded',
  }));
});

await new Promise((resolve) => server.listen(54332, '127.0.0.1', resolve));

const res = await fetch('http://127.0.0.1:54332/functions/v1/record-punch', {
  method: 'POST',
  headers: { 'Content-Type': 'application/json' },
  body: JSON.stringify({ request_id: requestId, challenge: 'unused' }),
});
const body = await res.json();
server.close();

const punchesAfter = psql('SELECT count(*) FROM public.punches;');
const saved = psql(`SELECT count(*) FROM public.punch_attempts WHERE request_id = '${requestId}';`);
const accepted = body?.accepted === true;
const out = {
  status: res.status,
  accepted,
  providerMessage: body?.message ?? null,
  punchesUnchanged: punchesBefore === punchesAfter,
  localAttemptSaved: saved !== '0',
};
if (out.status !== 429 || out.accepted || !out.punchesUnchanged || out.localAttemptSaved) {
  throw new Error(JSON.stringify(out));
}
console.log(JSON.stringify(out));
