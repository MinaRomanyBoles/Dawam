import { randomUUID } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

const API = 'http://127.0.0.1:54321';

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

function readJob() {
  const raw = psql(`
    SELECT coalesce(json_agg(json_build_object(
      'jobid', jobid, 'schedule', schedule, 'command', command, 'active', active, 'jobname', jobname
    )), '[]'::json)
    FROM cron.job WHERE jobname = 'dawam-recover-due-work';
  `);
  return JSON.parse(raw || '[]');
}

function setJobActive(active) {
  psql(`
    SELECT cron.alter_job(jobid, active := ${active ? 'true' : 'false'})
    FROM cron.job
    WHERE jobname = 'dawam-recover-due-work';
  `);
}

function restoreJob(original) {
  const current = readJob();
  if (!current.length) {
    const job = original[0];
    const schedule = job?.schedule || '* * * * *';
    const command = job?.command || 'SELECT private.recover_due_work_job()';
    psql(
      `SELECT cron.schedule('dawam-recover-due-work', '${String(schedule).replace(/'/g, "''")}', $cmd$${command}$cmd$);`,
    );
  }
  const active = original.length ? Boolean(original[0].active) : true;
  setJobActive(active);
}

const env = load('.env');
const secrets = load(`${process.env.TEMP || '/tmp'}/dawam-acc-live.env`);
const anon = env.SUPABASE_ANON_KEY;
const companyId = randomUUID();
const branchId = randomUUID();
const employeeId = randomUUID();
const assignmentId = randomUUID();
const managerId = psql(`SELECT id FROM auth.users WHERE email = '${secrets.ACC_MANAGER_EMAIL.replace(/'/g, "''")}';`);
const originalJob = readJob();
let cleaned = false;

function cleanupFixtures() {
  if (cleaned) return;
  psql(`
DELETE FROM public.report_rows WHERE company_id = '${companyId}';
DELETE FROM public.report_runs WHERE company_id = '${companyId}';
DELETE FROM public.alerts WHERE company_id = '${companyId}';
DELETE FROM public.audit_events WHERE company_id = '${companyId}';
DELETE FROM public.operational_days WHERE company_id = '${companyId}';
DELETE FROM public.reviews WHERE company_id = '${companyId}';
DELETE FROM public.intervals WHERE company_id = '${companyId}';
DELETE FROM public.punches WHERE company_id = '${companyId}';
DELETE FROM public.shift_instances WHERE company_id = '${companyId}';
DELETE FROM public.assignments WHERE company_id = '${companyId}';
DELETE FROM public.schedule_versions WHERE company_id = '${companyId}';
DELETE FROM public.employees WHERE company_id = '${companyId}';
DELETE FROM public.branches WHERE company_id = '${companyId}';
DELETE FROM public.branch_periods WHERE company_id = '${companyId}';
DELETE FROM public.companies WHERE id = '${companyId}';
`);
  cleaned = true;
}

try {
  setJobActive(false);
  psql(`
INSERT INTO public.companies (id, owner_id, name)
VALUES ('${companyId}', '${managerId}', 'ACC-T31-GAP');
INSERT INTO public.branches (company_id, id, name)
VALUES ('${companyId}', '${branchId}', 'Gap HQ');
INSERT INTO public.employees (company_id, id, employee_code, name)
VALUES ('${companyId}', '${employeeId}', '310031', 'Gap Emp');
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES ('${companyId}', '${assignmentId}', '${employeeId}', '${branchId}', daterange(private.cairo_date(now()) - 1, private.cairo_date(now()) + 1, '[)'), 'hire');
INSERT INTO public.schedule_versions (company_id, active_dates, week_pattern, timezone) VALUES (
  '${companyId}', daterange('2026-01-01', NULL, '[)'),
  '{"1":{"start":"09:00","end":"17:00"},"2":{"start":"09:00","end":"17:00"},"3":{"start":"09:00","end":"17:00"},"4":{"start":"09:00","end":"17:00"},"5":{"start":"09:00","end":"17:00"},"6":{"start":"09:00","end":"17:00"},"7":{"start":"09:00","end":"17:00"}}'::jsonb,
  'Africa/Cairo'
);
`);

  const missingBefore = psql(`
    SELECT count(*) FROM public.operational_days
    WHERE company_id = '${companyId}' AND workday = private.cairo_date(now()) - 1;
  `);

  const authRes = await fetch(`${API}/auth/v1/token?grant_type=password`, {
    method: 'POST',
    headers: { apikey: anon, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      email: secrets.ACC_MANAGER_EMAIL,
      password: secrets.ACC_MANAGER_PASSWORD,
    }),
  });
  const authBody = await authRes.json();
  if (!authRes.ok) {
    throw new Error(`auth failed ${authRes.status}`);
  }

  const dashHeaders = {
    apikey: anon,
    Authorization: `Bearer ${authBody.access_token}`,
    'Content-Type': 'application/json',
  };
  const dash = await fetch(`${API}/rest/v1/rpc/read_dashboard`, {
    method: 'POST',
    headers: dashHeaders,
    body: JSON.stringify({ p_company_id: companyId }),
  });
  const dashBody = await dash.json();
  const recovered = psql(`
    SELECT count(*) FROM public.operational_days
    WHERE company_id = '${companyId}' AND workday = private.cairo_date(now()) - 1;
  `);
  const versionAfterFirst = psql(`
    SELECT coalesce(max(source_version), 0) FROM public.operational_days
    WHERE company_id = '${companyId}' AND workday = private.cairo_date(now()) - 1;
  `);
  const reports = psql(`SELECT count(*) FROM public.report_runs WHERE company_id = '${companyId}';`);
  const versionBeforeSecond = psql(`
    SELECT coalesce(max(source_version), 0) FROM public.operational_days
    WHERE company_id = '${companyId}' AND workday = private.cairo_date(now()) - 1;
  `);
  const dashAgain = await fetch(`${API}/rest/v1/rpc/read_dashboard`, {
    method: 'POST',
    headers: dashHeaders,
    body: JSON.stringify({ p_company_id: companyId }),
  });
  await dashAgain.json();
  const versionAfterSecond = psql(`
    SELECT coalesce(max(source_version), 0) FROM public.operational_days
    WHERE company_id = '${companyId}' AND workday = private.cairo_date(now()) - 1;
  `);

  restoreJob(originalJob);
  const jobActive = psql(`SELECT active FROM cron.job WHERE jobname = 'dawam-recover-due-work' LIMIT 1;`);
  psql(`SELECT private.recover_due_work_job();`);
  const recoveredAgain = psql(`
    SELECT count(*) FROM public.operational_days
    WHERE company_id = '${companyId}' AND workday = private.cairo_date(now()) - 1;
  `);

  const shiftId = psql(`
    SELECT id FROM public.shift_instances
    WHERE company_id = '${companyId}' AND workday = private.cairo_date(now()) - 1
    LIMIT 1;
  `);
  psql(`
    INSERT INTO public.punches (company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason)
    VALUES (
      '${companyId}', '${employeeId}', '${branchId}', '${assignmentId}', '${shiftId}',
      'IN', private.cairo_ts(private.cairo_date(now()) - 1, '09:00'), 'manual', '${managerId}', 't31 in'
    );
    SELECT private.rebuild_shift('${companyId}', '${shiftId}');
    SELECT private.rebuild_shift('${companyId}', '${shiftId}');
  `);
  const alertsOnce = psql(`
    SELECT count(*) FROM public.alerts
    WHERE company_id = '${companyId}' AND source_key = 'shift_end:${shiftId}' AND resolved_at IS NULL;
  `);
  const dashAlert = await fetch(`${API}/rest/v1/rpc/read_dashboard`, {
    method: 'POST',
    headers: dashHeaders,
    body: JSON.stringify({ p_company_id: companyId }),
  });
  const dashAlertBody = await dashAlert.json();
  const counterBefore = Number(dashAlertBody?.open_alerts ?? 0);
  psql(`
    INSERT INTO public.punches (company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason)
    VALUES (
      '${companyId}', '${employeeId}', '${branchId}', '${assignmentId}', '${shiftId}',
      'OUT', private.cairo_ts(private.cairo_date(now()) - 1, '17:00'), 'manual', '${managerId}', 't31 out'
    );
    SELECT private.rebuild_shift('${companyId}', '${shiftId}');
  `);
  const dashResolved = await fetch(`${API}/rest/v1/rpc/read_dashboard`, {
    method: 'POST',
    headers: dashHeaders,
    body: JSON.stringify({ p_company_id: companyId }),
  });
  const dashResolvedBody = await dashResolved.json();
  const counterAfter = Number(dashResolvedBody?.open_alerts ?? 0);
  const reportsAfter = psql(`SELECT count(*) FROM public.report_runs WHERE company_id = '${companyId}';`);

  const out = {
    jobDisabled: true,
    missingBefore,
    dashboardStatus: dash.status,
    recoveredAfterDashboard: recovered,
    reportsAfterDashboard: reports,
    versionAfterFirst,
    versionBeforeSecond,
    versionStable: versionAfterFirst === versionBeforeSecond && versionBeforeSecond === versionAfterSecond,
    jobReturned: jobActive === 't',
    recoveredAfterJob: recoveredAgain,
    alertsOnce,
    counterDropped: counterAfter < counterBefore,
    reportsAfterResolve: reportsAfter,
    dashboardOk: dash.ok && dashBody != null,
  };
  if (
    missingBefore !== '0' ||
    recovered !== '1' ||
    reports !== '0' ||
    !out.versionStable ||
    !out.jobReturned ||
    recoveredAgain !== '1' ||
    alertsOnce !== '1' ||
    !out.counterDropped ||
    reportsAfter !== '0' ||
    !dash.ok
  ) {
    throw new Error(JSON.stringify(out));
  }
  console.log(JSON.stringify(out));
} finally {
  try {
    cleanupFixtures();
  } finally {
    restoreJob(originalJob);
  }
}
