import { createServer } from 'node:http';
import { existsSync } from 'node:fs';

const upstreamBase = process.env.UPSTREAM || 'http://supabase_kong_dawam_app:8000';
const armFile = process.env.DROP_ARM_FILE || '/tmp/dawam-t15-drop.arm';
const port = Number(process.env.PORT || 54333);

const server = createServer(async (req, res) => {
  const chunks = [];
  for await (const chunk of req) chunks.push(chunk);
  const body = Buffer.concat(chunks);
  const fwdHeaders = { ...req.headers, host: new URL(upstreamBase).host };
  delete fwdHeaders['content-length'];
  const upstream = await fetch(`${upstreamBase}${req.url}`, {
    method: req.method,
    headers: fwdHeaders,
    body: req.method === 'GET' || req.method === 'HEAD' ? undefined : body,
  });
  const buf = Buffer.from(await upstream.arrayBuffer());
  if (
    existsSync(armFile) &&
    req.url?.includes('/rpc/employee_record_punch') &&
    upstream.ok
  ) {
    req.socket.destroy();
    return;
  }
  res.writeHead(upstream.status, {
    'content-type': upstream.headers.get('content-type') || 'application/json',
  });
  res.end(buf);
});

server.listen(port, '0.0.0.0');
