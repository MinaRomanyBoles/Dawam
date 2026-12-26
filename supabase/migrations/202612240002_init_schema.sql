-- 26 public business tables. Challenges/rate-limits are created in private below.

CREATE TABLE public.companies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id uuid NOT NULL,
  name text NOT NULL,
  archived_at timestamptz,
  version integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.branches (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  name text NOT NULL,
  latitude double precision,
  longitude double precision,
  location_required boolean NOT NULL DEFAULT false,
  archived_at timestamptz,
  version integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.departments (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  branch_id uuid NOT NULL,
  name text NOT NULL,
  name_normalized text GENERATED ALWAYS AS (lower(btrim(name))) STORED,
  archived_at timestamptz,
  version integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.employees (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  employee_code text NOT NULL,
  name text NOT NULL,
  archived_at timestamptz,
  version integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.employee_secrets (
  company_id uuid NOT NULL,
  employee_id uuid NOT NULL,
  pin_hash text NOT NULL,
  credential_version integer NOT NULL DEFAULT 1,
  changed_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, employee_id)
);

CREATE TABLE public.assignments (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  employee_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  department_id uuid,
  active_dates daterange NOT NULL,
  entry_reason text NOT NULL DEFAULT 'hire',
  version integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.transfers (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  employee_id uuid NOT NULL,
  from_assignment_id uuid NOT NULL,
  to_branch_id uuid NOT NULL,
  to_department_id uuid,
  effective_on date NOT NULL,
  state text NOT NULL DEFAULT 'pending',
  blocked_reason text,
  version integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.schedule_versions (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  branch_id uuid,
  employee_id uuid,
  active_dates daterange NOT NULL,
  week_pattern jsonb NOT NULL,
  timezone text NOT NULL DEFAULT 'Africa/Cairo',
  version integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.exceptions (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  branch_id uuid,
  employee_id uuid,
  workday date NOT NULL,
  kind text NOT NULL,
  shift_override jsonb,
  reason text,
  version integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.shift_instances (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  assignment_id uuid NOT NULL,
  employee_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  workday date NOT NULL,
  schedule_id uuid,
  starts_at timestamptz,
  ends_at timestamptz,
  day_kind text NOT NULL,
  flags jsonb NOT NULL DEFAULT '{}'::jsonb,
  rule_snapshot jsonb NOT NULL DEFAULT '{}'::jsonb,
  version integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.branch_tokens (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  branch_id uuid NOT NULL,
  token_digest text NOT NULL,
  issued_at timestamptz NOT NULL DEFAULT now(),
  revoked_at timestamptz,
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.sessions (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  branch_id uuid NOT NULL,
  validity tstzrange NOT NULL,
  state text NOT NULL DEFAULT 'active',
  stopped_at timestamptz,
  version integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.policy_versions (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  branch_id uuid NOT NULL,
  session_id uuid NOT NULL,
  revision integer NOT NULL,
  requires_qr boolean NOT NULL DEFAULT false,
  requires_location boolean NOT NULL DEFAULT false,
  lat double precision,
  lng double precision,
  effective_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.punch_attempts (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL,
  employee_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  policy_id uuid,
  action text NOT NULL,
  result text NOT NULL,
  reason_code text,
  received_at timestamptz NOT NULL DEFAULT now(),
  credential_version integer NOT NULL,
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.location_evidence (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  attempt_id uuid NOT NULL,
  lat double precision NOT NULL,
  lng double precision NOT NULL,
  accuracy_m double precision NOT NULL,
  measured_at timestamptz NOT NULL,
  distance_m double precision,
  verdict text NOT NULL,
  reason_code text,
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.punches (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  employee_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  assignment_id uuid NOT NULL,
  shift_id uuid NOT NULL,
  attempt_id uuid,
  action text NOT NULL,
  occurred_at timestamptz NOT NULL,
  source text NOT NULL,
  actor_id uuid,
  reason text,
  version integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.punch_revisions (
  company_id uuid NOT NULL,
  punch_id uuid NOT NULL,
  revision integer NOT NULL,
  effective_action text NOT NULL,
  occurred_at timestamptz NOT NULL,
  shift_id uuid NOT NULL,
  voided boolean NOT NULL DEFAULT false,
  reason text NOT NULL,
  actor_id uuid NOT NULL,
  changed_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, punch_id, revision)
);

CREATE TABLE public.intervals (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  employee_id uuid NOT NULL,
  shift_id uuid NOT NULL,
  entry_id uuid,
  exit_id uuid,
  state text NOT NULL,
  started_at timestamptz,
  ended_at timestamptz,
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.reviews (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  shift_id uuid NOT NULL,
  kind text NOT NULL,
  source_key text NOT NULL,
  status text NOT NULL DEFAULT 'open',
  decision jsonb,
  decided_by uuid,
  decided_at timestamptz,
  reason text,
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.operational_days (
  company_id uuid NOT NULL,
  shift_id uuid NOT NULL,
  employee_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  workday date NOT NULL,
  status text NOT NULL,
  partial boolean NOT NULL DEFAULT false,
  recorded bigint,
  inside bigint,
  covered bigint,
  before_shift bigint,
  after_shift bigint,
  off_day bigint,
  late bigint,
  early bigint,
  gap bigint,
  shortfall bigint,
  computed_at timestamptz NOT NULL DEFAULT now(),
  source_version bigint NOT NULL DEFAULT 1,
  PRIMARY KEY (company_id, shift_id)
);

CREATE TABLE public.alerts (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  branch_id uuid NOT NULL,
  kind text NOT NULL,
  source_key text NOT NULL,
  raised_at timestamptz NOT NULL DEFAULT now(),
  resolved_at timestamptz,
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.audit_events (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  actor_id uuid,
  entity_type text NOT NULL,
  entity_key text NOT NULL,
  action text NOT NULL,
  reason text,
  old_values jsonb,
  new_values jsonb,
  event_time timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.branch_periods (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  branch_id uuid NOT NULL,
  month_start date NOT NULL,
  source_version bigint NOT NULL DEFAULT 1,
  state text NOT NULL DEFAULT 'open',
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.closures (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  period_id uuid NOT NULL,
  revision integer NOT NULL,
  source_version bigint NOT NULL,
  closed_by uuid NOT NULL,
  closed_at timestamptz NOT NULL DEFAULT now(),
  snapshot jsonb NOT NULL,
  reopened_by uuid,
  reopened_at timestamptz,
  reopen_reason text,
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.report_runs (
  company_id uuid NOT NULL,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  report_type text NOT NULL,
  filters jsonb NOT NULL,
  filter_key text NOT NULL,
  source_versions jsonb NOT NULL DEFAULT '{}'::jsonb,
  calculated_at timestamptz NOT NULL DEFAULT now(),
  initiated_by uuid NOT NULL,
  request_id uuid NOT NULL,
  row_count integer NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'success',
  error_code text,
  PRIMARY KEY (company_id, id)
);

CREATE TABLE public.report_rows (
  company_id uuid NOT NULL,
  run_id uuid NOT NULL,
  row_no integer NOT NULL,
  row_kind text NOT NULL,
  payload jsonb NOT NULL,
  PRIMARY KEY (company_id, run_id, row_no)
);

-- Short-lived private storage. Not counted among the 26 business tables.
CREATE TABLE private.punch_challenges (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  request_id uuid NOT NULL,
  company_id uuid NOT NULL,
  employee_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  action text NOT NULL,
  credential_version integer NOT NULL,
  policy_id uuid,
  challenge_digest text NOT NULL,
  expires_at timestamptz NOT NULL,
  consumed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE private.punch_rate_limits (
  identity_key text PRIMARY KEY,
  fail_count integer NOT NULL DEFAULT 0,
  locked_until timestamptz,
  last_fail_at timestamptz,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX punch_challenges_request_uidx
  ON private.punch_challenges (request_id)
  WHERE consumed_at IS NULL;
