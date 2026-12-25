import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';

const API = 'http://127.0.0.1:54321';
const MAIL = 'http://127.0.0.1:54324';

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

function tokenFrom(text) {
  const match = String(text || '').match(/token=([^&\s"]+)/);
  return match ? decodeURIComponent(match[1]) : null;
}

const env = envFile();
const anon = env.SUPABASE_ANON_KEY;
const email = `acc-mail-${Date.now()}@example.test`;
const password = `Acc-${randomUUID()}`;
const nextPassword = `Nxt-${randomUUID()}`;
const headers = { apikey: anon, 'Content-Type': 'application/json' };

const signup = await jsonFetch(`${API}/auth/v1/signup`, {
  method: 'POST',
  headers,
  body: { email, password },
});
if (signup.status >= 400) throw new Error(`signup failed ${signup.status}`);
if (signup.data?.access_token) throw new Error('signup created a session before confirm');

async function matchingMessages() {
  const list = await jsonFetch(`${MAIL}/api/v1/messages`);
  const messages = list.data?.messages || list.data || [];
  return (Array.isArray(messages) ? messages : []).filter((item) =>
    JSON.stringify(item).includes(email),
  );
}

async function latestMail(minCount = 1) {
  for (let i = 0; i < 20; i++) {
    const hits = await matchingMessages();
    const hit = hits[0];
    if (hits.length >= minCount && (hit?.ID || hit?.id)) {
      const id = hit.ID || hit.id;
      const full = await jsonFetch(`${MAIL}/api/v1/message/${id}`);
      return full.data || hit;
    }
    await new Promise((r) => setTimeout(r, 500));
  }
  return null;
}

const confirmMail = await latestMail();
if (!confirmMail) throw new Error('confirm mail missing');
const confirmToken = tokenFrom(confirmMail.Text || confirmMail.HTML || confirmMail.Snippet || JSON.stringify(confirmMail));
if (!confirmToken) throw new Error('confirm token missing');
const confirmed = await jsonFetch(`${API}/auth/v1/verify`, {
  method: 'POST',
  headers,
  body: { type: 'signup', token: confirmToken, email },
});
if (confirmed.status >= 400) {
  const alt = await fetch(
    `${API}/auth/v1/verify?token=${encodeURIComponent(confirmToken)}&type=signup&redirect_to=${encodeURIComponent('dawam://auth/callback')}`,
    { headers: { apikey: anon }, redirect: 'manual' },
  );
  if (alt.status >= 400) throw new Error('confirm failed');
}

const login = await jsonFetch(`${API}/auth/v1/token?grant_type=password`, {
  method: 'POST',
  headers,
  body: { email, password },
});
if (login.status !== 200 || !login.data?.access_token) throw new Error('login failed');

const recover = await jsonFetch(`${API}/auth/v1/recover`, {
  method: 'POST',
  headers,
  body: { email },
});
if (recover.status >= 400) throw new Error('recover failed');
const recoverMail = await latestMail(2);
const recoverToken = tokenFrom(recoverMail?.Text || recoverMail?.HTML || JSON.stringify(recoverMail || {}));
if (!recoverToken) throw new Error('recovery token missing');
let recovered = await jsonFetch(`${API}/auth/v1/verify`, {
  method: 'POST',
  headers,
  body: { type: 'recovery', token: recoverToken, email },
});
let recoveryAccess = recovered.data?.access_token;
if (!recoveryAccess) {
  recovered = await jsonFetch(`${API}/auth/v1/verify`, {
    method: 'POST',
    headers,
    body: { type: 'recovery', token_hash: recoverToken },
  });
  recoveryAccess = recovered.data?.access_token;
}
if (!recoveryAccess) {
  const alt = await fetch(
    `${API}/auth/v1/verify?token=${encodeURIComponent(recoverToken)}&type=recovery&redirect_to=${encodeURIComponent('dawam://auth/recovery')}`,
    { headers: { apikey: anon }, redirect: 'manual' },
  );
  const location = alt.headers.get('location') || '';
  const hash = location.includes('#') ? location.split('#')[1] : location.split('?')[1] || '';
  recoveryAccess = new URLSearchParams(hash).get('access_token');
}
if (!recoveryAccess) throw new Error('recovery session missing');
const updated = await jsonFetch(`${API}/auth/v1/user`, {
  method: 'PUT',
  headers: { ...headers, Authorization: `Bearer ${recoveryAccess}` },
  body: { password: nextPassword },
});
if (updated.status >= 400) throw new Error('password update failed');
const oldLogin = await jsonFetch(`${API}/auth/v1/token?grant_type=password`, {
  method: 'POST',
  headers,
  body: { email, password },
});
const newLogin = await jsonFetch(`${API}/auth/v1/token?grant_type=password`, {
  method: 'POST',
  headers,
  body: { email, password: nextPassword },
});
if (oldLogin.status < 400) throw new Error('old password still worked');
if (newLogin.status !== 200) throw new Error('new password failed');
console.log(
  JSON.stringify({
    signupNoSession: true,
    confirmMail: true,
    login: true,
    recovery: true,
    oldPasswordRejected: true,
    newPasswordAccepted: true,
  }),
);
