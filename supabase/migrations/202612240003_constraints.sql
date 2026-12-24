-- Composite keys, exclusion constraints, checks, and indexes.

ALTER TABLE public.companies
  ADD CONSTRAINT companies_owner_fk FOREIGN KEY (owner_id) REFERENCES auth.users (id),
  ADD CONSTRAINT companies_name_chk CHECK (length(btrim(name)) > 0),
  ADD CONSTRAINT companies_version_chk CHECK (version >= 1);

ALTER TABLE public.branches
  ADD CONSTRAINT branches_company_fk FOREIGN KEY (company_id) REFERENCES public.companies (id),
  ADD CONSTRAINT branches_name_chk CHECK (length(btrim(name)) > 0),
  ADD CONSTRAINT branches_coords_pair_chk CHECK (
    (latitude IS NULL AND longitude IS NULL)
    OR (
      latitude IS NOT NULL AND longitude IS NOT NULL
      AND latitude BETWEEN -90 AND 90
      AND longitude BETWEEN -180 AND 180
    )
  ),
  ADD CONSTRAINT branches_location_required_chk CHECK (
    NOT location_required OR (latitude IS NOT NULL AND longitude IS NOT NULL)
  ),
  ADD CONSTRAINT branches_company_id_uidx UNIQUE (company_id, id);

ALTER TABLE public.departments
  ADD CONSTRAINT departments_company_fk FOREIGN KEY (company_id) REFERENCES public.companies (id),
  ADD CONSTRAINT departments_branch_fk FOREIGN KEY (company_id, branch_id)
    REFERENCES public.branches (company_id, id),
  ADD CONSTRAINT departments_name_chk CHECK (length(btrim(name)) > 0),
  ADD CONSTRAINT departments_branch_name_uidx UNIQUE (company_id, branch_id, name_normalized);

ALTER TABLE public.employees
  ADD CONSTRAINT employees_company_fk FOREIGN KEY (company_id) REFERENCES public.companies (id),
  ADD CONSTRAINT employees_code_chk CHECK (
    employee_code = btrim(employee_code)
    AND length(employee_code) BETWEEN 1 AND 32
    AND employee_code ~ '^[0-9A-Za-z_-]+$'
  ),
  ADD CONSTRAINT employees_name_chk CHECK (length(btrim(name)) > 0),
  ADD CONSTRAINT employees_code_global_uidx UNIQUE (employee_code);

ALTER TABLE public.employee_secrets
  ADD CONSTRAINT employee_secrets_employee_fk FOREIGN KEY (company_id, employee_id)
    REFERENCES public.employees (company_id, id),
  ADD CONSTRAINT employee_secrets_hash_chk CHECK (length(pin_hash) > 20),
  ADD CONSTRAINT employee_secrets_version_chk CHECK (credential_version >= 1);

ALTER TABLE public.assignments
  ADD CONSTRAINT assignments_employee_fk FOREIGN KEY (company_id, employee_id)
    REFERENCES public.employees (company_id, id),
  ADD CONSTRAINT assignments_branch_fk FOREIGN KEY (company_id, branch_id)
    REFERENCES public.branches (company_id, id),
  ADD CONSTRAINT assignments_department_fk FOREIGN KEY (company_id, department_id)
    REFERENCES public.departments (company_id, id),
  ADD CONSTRAINT assignments_range_chk CHECK (
    NOT isempty(active_dates)
    AND lower_inc(active_dates)
    AND NOT upper_inc(active_dates)
  ),
  ADD CONSTRAINT assignments_no_overlap EXCLUDE USING gist (
    company_id WITH =,
    employee_id WITH =,
    active_dates WITH &&
  );

ALTER TABLE public.transfers
  ADD CONSTRAINT transfers_employee_fk FOREIGN KEY (company_id, employee_id)
    REFERENCES public.employees (company_id, id),
  ADD CONSTRAINT transfers_from_fk FOREIGN KEY (company_id, from_assignment_id)
    REFERENCES public.assignments (company_id, id),
  ADD CONSTRAINT transfers_to_branch_fk FOREIGN KEY (company_id, to_branch_id)
    REFERENCES public.branches (company_id, id),
  ADD CONSTRAINT transfers_to_dept_fk FOREIGN KEY (company_id, to_department_id)
    REFERENCES public.departments (company_id, id),
  ADD CONSTRAINT transfers_state_chk CHECK (
    state IN ('pending', 'blocked', 'applied', 'cancelled', 'failed')
  );

ALTER TABLE public.schedule_versions
  ADD CONSTRAINT schedule_versions_company_fk FOREIGN KEY (company_id) REFERENCES public.companies (id),
  ADD CONSTRAINT schedule_versions_branch_fk FOREIGN KEY (company_id, branch_id)
    REFERENCES public.branches (company_id, id),
  ADD CONSTRAINT schedule_versions_employee_fk FOREIGN KEY (company_id, employee_id)
    REFERENCES public.employees (company_id, id),
  ADD CONSTRAINT schedule_versions_scope_chk CHECK (
    NOT (branch_id IS NOT NULL AND employee_id IS NOT NULL)
  ),
  ADD CONSTRAINT schedule_versions_tz_chk CHECK (timezone = 'Africa/Cairo'),
  ADD CONSTRAINT schedule_versions_range_chk CHECK (
    NOT isempty(active_dates) AND lower_inc(active_dates) AND NOT upper_inc(active_dates)
  ),
  ADD CONSTRAINT schedule_versions_pattern_chk CHECK (jsonb_typeof(week_pattern) = 'object');

ALTER TABLE public.schedule_versions
  ADD CONSTRAINT schedule_company_no_overlap EXCLUDE USING gist (
    company_id WITH =,
    active_dates WITH &&
  ) WHERE (branch_id IS NULL AND employee_id IS NULL);

ALTER TABLE public.schedule_versions
  ADD CONSTRAINT schedule_branch_no_overlap EXCLUDE USING gist (
    company_id WITH =,
    branch_id WITH =,
    active_dates WITH &&
  ) WHERE (branch_id IS NOT NULL AND employee_id IS NULL);

ALTER TABLE public.schedule_versions
  ADD CONSTRAINT schedule_employee_no_overlap EXCLUDE USING gist (
    company_id WITH =,
    employee_id WITH =,
    active_dates WITH &&
  ) WHERE (employee_id IS NOT NULL);

ALTER TABLE public.exceptions
  ADD CONSTRAINT exceptions_company_fk FOREIGN KEY (company_id) REFERENCES public.companies (id),
  ADD CONSTRAINT exceptions_branch_fk FOREIGN KEY (company_id, branch_id)
    REFERENCES public.branches (company_id, id),
  ADD CONSTRAINT exceptions_employee_fk FOREIGN KEY (company_id, employee_id)
    REFERENCES public.employees (company_id, id),
  ADD CONSTRAINT exceptions_scope_chk CHECK (
    NOT (branch_id IS NOT NULL AND employee_id IS NOT NULL)
  ),
  ADD CONSTRAINT exceptions_kind_chk CHECK (
    kind IN ('holiday', 'rest', 'leave', 'mission', 'exempt', 'shift')
  );

CREATE UNIQUE INDEX exceptions_scope_day_kind_uidx
  ON public.exceptions (
    company_id,
    COALESCE(branch_id, '00000000-0000-0000-0000-000000000000'::uuid),
    COALESCE(employee_id, '00000000-0000-0000-0000-000000000000'::uuid),
    workday,
    kind
  );

ALTER TABLE public.shift_instances
  ADD CONSTRAINT shift_instances_assignment_fk FOREIGN KEY (company_id, assignment_id)
    REFERENCES public.assignments (company_id, id),
  ADD CONSTRAINT shift_instances_employee_fk FOREIGN KEY (company_id, employee_id)
    REFERENCES public.employees (company_id, id),
  ADD CONSTRAINT shift_instances_branch_fk FOREIGN KEY (company_id, branch_id)
    REFERENCES public.branches (company_id, id),
  ADD CONSTRAINT shift_instances_schedule_fk FOREIGN KEY (company_id, schedule_id)
    REFERENCES public.schedule_versions (company_id, id),
  ADD CONSTRAINT shift_instances_kind_chk CHECK (
    day_kind IN ('work', 'holiday', 'rest', 'leave', 'mission', 'exempt', 'off_service', 'missing_schedule')
  ),
  ADD CONSTRAINT shift_instances_window_chk CHECK (
    (starts_at IS NULL AND ends_at IS NULL)
    OR (starts_at IS NOT NULL AND ends_at IS NOT NULL AND starts_at < ends_at)
  ),
  ADD CONSTRAINT shift_instances_emp_assign_day_uidx UNIQUE (company_id, employee_id, assignment_id, workday);

ALTER TABLE public.branch_tokens
  ADD CONSTRAINT branch_tokens_branch_fk FOREIGN KEY (company_id, branch_id)
    REFERENCES public.branches (company_id, id),
  ADD CONSTRAINT branch_tokens_digest_uidx UNIQUE (token_digest);

CREATE UNIQUE INDEX branch_tokens_one_active_uidx
  ON public.branch_tokens (company_id, branch_id)
  WHERE revoked_at IS NULL;

ALTER TABLE public.sessions
  ADD CONSTRAINT sessions_branch_fk FOREIGN KEY (company_id, branch_id)
    REFERENCES public.branches (company_id, id),
  ADD CONSTRAINT sessions_state_chk CHECK (state IN ('active', 'stopped', 'expired')),
  ADD CONSTRAINT sessions_range_chk CHECK (
    NOT isempty(validity) AND lower_inc(validity) AND NOT upper_inc(validity)
  ),
  ADD CONSTRAINT sessions_stop_chk CHECK (
    (state = 'stopped' AND stopped_at IS NOT NULL)
    OR (state <> 'stopped')
  );

ALTER TABLE public.sessions
  ADD CONSTRAINT sessions_active_no_overlap EXCLUDE USING gist (
    company_id WITH =,
    branch_id WITH =,
    validity WITH &&
  ) WHERE (state = 'active');

ALTER TABLE public.policy_versions
  ADD CONSTRAINT policy_versions_branch_fk FOREIGN KEY (company_id, branch_id)
    REFERENCES public.branches (company_id, id),
  ADD CONSTRAINT policy_versions_session_fk FOREIGN KEY (company_id, session_id)
    REFERENCES public.sessions (company_id, id),
  ADD CONSTRAINT policy_versions_revision_uidx UNIQUE (company_id, session_id, revision),
  ADD CONSTRAINT policy_versions_coords_chk CHECK (
    (lat IS NULL AND lng IS NULL)
    OR (lat IS NOT NULL AND lng IS NOT NULL AND lat BETWEEN -90 AND 90 AND lng BETWEEN -180 AND 180)
  ),
  ADD CONSTRAINT policy_versions_location_chk CHECK (
    NOT requires_location OR (lat IS NOT NULL AND lng IS NOT NULL)
  );

ALTER TABLE public.punch_attempts
  ADD CONSTRAINT punch_attempts_employee_fk FOREIGN KEY (company_id, employee_id)
    REFERENCES public.employees (company_id, id),
  ADD CONSTRAINT punch_attempts_branch_fk FOREIGN KEY (company_id, branch_id)
    REFERENCES public.branches (company_id, id),
  ADD CONSTRAINT punch_attempts_policy_fk FOREIGN KEY (company_id, policy_id)
    REFERENCES public.policy_versions (company_id, id),
  ADD CONSTRAINT punch_attempts_action_chk CHECK (action IN ('IN', 'OUT')),
  ADD CONSTRAINT punch_attempts_result_chk CHECK (result IN ('accepted', 'rejected')),
  ADD CONSTRAINT punch_attempts_request_uidx UNIQUE (request_id);

ALTER TABLE public.location_evidence
  ADD CONSTRAINT location_evidence_attempt_fk FOREIGN KEY (company_id, attempt_id)
    REFERENCES public.punch_attempts (company_id, id),
  ADD CONSTRAINT location_evidence_attempt_uidx UNIQUE (company_id, attempt_id),
  ADD CONSTRAINT location_evidence_coords_chk CHECK (
    lat BETWEEN -90 AND 90 AND lng BETWEEN -180 AND 180 AND accuracy_m >= 0
  );

ALTER TABLE public.punches
  ADD CONSTRAINT punches_employee_fk FOREIGN KEY (company_id, employee_id)
    REFERENCES public.employees (company_id, id),
  ADD CONSTRAINT punches_branch_fk FOREIGN KEY (company_id, branch_id)
    REFERENCES public.branches (company_id, id),
  ADD CONSTRAINT punches_assignment_fk FOREIGN KEY (company_id, assignment_id)
    REFERENCES public.assignments (company_id, id),
  ADD CONSTRAINT punches_shift_fk FOREIGN KEY (company_id, shift_id)
    REFERENCES public.shift_instances (company_id, id),
  ADD CONSTRAINT punches_attempt_fk FOREIGN KEY (company_id, attempt_id)
    REFERENCES public.punch_attempts (company_id, id),
  ADD CONSTRAINT punches_action_chk CHECK (action IN ('IN', 'OUT')),
  ADD CONSTRAINT punches_source_chk CHECK (source IN ('self', 'manual')),
  ADD CONSTRAINT punches_manual_chk CHECK (
    (source = 'self' AND attempt_id IS NOT NULL AND actor_id IS NULL)
    OR (source = 'manual' AND attempt_id IS NULL AND actor_id IS NOT NULL AND reason IS NOT NULL)
  );

CREATE UNIQUE INDEX punches_attempt_uidx
  ON public.punches (company_id, attempt_id)
  WHERE attempt_id IS NOT NULL;

ALTER TABLE public.punch_revisions
  ADD CONSTRAINT punch_revisions_punch_fk FOREIGN KEY (company_id, punch_id)
    REFERENCES public.punches (company_id, id),
  ADD CONSTRAINT punch_revisions_shift_fk FOREIGN KEY (company_id, shift_id)
    REFERENCES public.shift_instances (company_id, id),
  ADD CONSTRAINT punch_revisions_action_chk CHECK (effective_action IN ('IN', 'OUT')),
  ADD CONSTRAINT punch_revisions_rev_chk CHECK (revision >= 1);

ALTER TABLE public.intervals
  ADD CONSTRAINT intervals_employee_fk FOREIGN KEY (company_id, employee_id)
    REFERENCES public.employees (company_id, id),
  ADD CONSTRAINT intervals_shift_fk FOREIGN KEY (company_id, shift_id)
    REFERENCES public.shift_instances (company_id, id),
  ADD CONSTRAINT intervals_entry_fk FOREIGN KEY (company_id, entry_id)
    REFERENCES public.punches (company_id, id),
  ADD CONSTRAINT intervals_exit_fk FOREIGN KEY (company_id, exit_id)
    REFERENCES public.punches (company_id, id),
  ADD CONSTRAINT intervals_state_chk CHECK (state IN ('open', 'complete', 'missing_in', 'missing_out')),
  ADD CONSTRAINT intervals_ends_chk CHECK (
    (state = 'complete' AND entry_id IS NOT NULL AND exit_id IS NOT NULL)
    OR (state = 'open' AND entry_id IS NOT NULL AND exit_id IS NULL)
    OR (state = 'missing_out' AND entry_id IS NOT NULL AND exit_id IS NULL)
    OR (state = 'missing_in' AND entry_id IS NULL AND exit_id IS NOT NULL)
  );

CREATE UNIQUE INDEX intervals_entry_uidx
  ON public.intervals (company_id, entry_id)
  WHERE entry_id IS NOT NULL;

CREATE UNIQUE INDEX intervals_exit_uidx
  ON public.intervals (company_id, exit_id)
  WHERE exit_id IS NOT NULL;

CREATE UNIQUE INDEX intervals_one_open_uidx
  ON public.intervals (company_id, employee_id)
  WHERE state = 'open';

ALTER TABLE public.reviews
  ADD CONSTRAINT reviews_shift_fk FOREIGN KEY (company_id, shift_id)
    REFERENCES public.shift_instances (company_id, id),
  ADD CONSTRAINT reviews_status_chk CHECK (status IN ('open', 'decided'));

CREATE UNIQUE INDEX reviews_open_source_uidx
  ON public.reviews (company_id, source_key)
  WHERE status = 'open';

ALTER TABLE public.operational_days
  ADD CONSTRAINT operational_days_shift_fk FOREIGN KEY (company_id, shift_id)
    REFERENCES public.shift_instances (company_id, id),
  ADD CONSTRAINT operational_days_employee_fk FOREIGN KEY (company_id, employee_id)
    REFERENCES public.employees (company_id, id),
  ADD CONSTRAINT operational_days_branch_fk FOREIGN KEY (company_id, branch_id)
    REFERENCES public.branches (company_id, id),
  ADD CONSTRAINT operational_days_metrics_chk CHECK (
    (recorded IS NULL OR recorded >= 0)
    AND (inside IS NULL OR inside >= 0)
    AND (covered IS NULL OR covered >= 0)
    AND (before_shift IS NULL OR before_shift >= 0)
    AND (after_shift IS NULL OR after_shift >= 0)
    AND (off_day IS NULL OR off_day >= 0)
    AND (late IS NULL OR late >= 0)
    AND (early IS NULL OR early >= 0)
    AND (gap IS NULL OR gap >= 0)
    AND (shortfall IS NULL OR shortfall >= 0)
  );

ALTER TABLE public.alerts
  ADD CONSTRAINT alerts_branch_fk FOREIGN KEY (company_id, branch_id)
    REFERENCES public.branches (company_id, id);

CREATE UNIQUE INDEX alerts_open_source_uidx
  ON public.alerts (company_id, source_key)
  WHERE resolved_at IS NULL;

ALTER TABLE public.audit_events
  ADD CONSTRAINT audit_events_company_fk FOREIGN KEY (company_id) REFERENCES public.companies (id);

ALTER TABLE public.branch_periods
  ADD CONSTRAINT branch_periods_branch_fk FOREIGN KEY (company_id, branch_id)
    REFERENCES public.branches (company_id, id),
  ADD CONSTRAINT branch_periods_month_chk CHECK (month_start = date_trunc('month', month_start)::date),
  ADD CONSTRAINT branch_periods_state_chk CHECK (state IN ('open', 'closed')),
  ADD CONSTRAINT branch_periods_uidx UNIQUE (company_id, branch_id, month_start);

ALTER TABLE public.closures
  ADD CONSTRAINT closures_period_fk FOREIGN KEY (company_id, period_id)
    REFERENCES public.branch_periods (company_id, id),
  ADD CONSTRAINT closures_rev_chk CHECK (revision >= 1),
  ADD CONSTRAINT closures_period_rev_uidx UNIQUE (company_id, period_id, revision);

CREATE UNIQUE INDEX closures_one_active_uidx
  ON public.closures (company_id, period_id)
  WHERE reopened_at IS NULL;

ALTER TABLE public.report_runs
  ADD CONSTRAINT report_runs_company_fk FOREIGN KEY (company_id) REFERENCES public.companies (id),
  ADD CONSTRAINT report_runs_status_chk CHECK (status IN ('success', 'failed')),
  ADD CONSTRAINT report_runs_request_uidx UNIQUE (company_id, request_id);

ALTER TABLE public.report_rows
  ADD CONSTRAINT report_rows_run_fk FOREIGN KEY (company_id, run_id)
    REFERENCES public.report_runs (company_id, id);

-- Department must belong to the same branch as the assignment.
CREATE OR REPLACE FUNCTION private.enforce_assignment_department()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  dept_branch uuid;
BEGIN
  IF NEW.department_id IS NULL THEN
    RETURN NEW;
  END IF;
  SELECT d.branch_id INTO dept_branch
  FROM public.departments d
  WHERE d.company_id = NEW.company_id AND d.id = NEW.department_id;
  IF dept_branch IS DISTINCT FROM NEW.branch_id THEN
    RAISE EXCEPTION 'department_branch_mismatch' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.enforce_assignment_department() FROM PUBLIC;

CREATE TRIGGER assignments_department_branch
  BEFORE INSERT OR UPDATE ON public.assignments
  FOR EACH ROW
  EXECUTE FUNCTION private.enforce_assignment_department();

CREATE OR REPLACE FUNCTION private.enforce_transfer_department()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  dept_branch uuid;
BEGIN
  IF NEW.to_department_id IS NULL THEN
    RETURN NEW;
  END IF;
  SELECT d.branch_id INTO dept_branch
  FROM public.departments d
  WHERE d.company_id = NEW.company_id AND d.id = NEW.to_department_id;
  IF dept_branch IS DISTINCT FROM NEW.to_branch_id THEN
    RAISE EXCEPTION 'department_branch_mismatch' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.enforce_transfer_department() FROM PUBLIC;

CREATE TRIGGER transfers_department_branch
  BEFORE INSERT OR UPDATE ON public.transfers
  FOR EACH ROW
  EXECUTE FUNCTION private.enforce_transfer_department();

-- Active employee cap of 100, locked on the company row.
CREATE OR REPLACE FUNCTION private.enforce_active_employee_cap()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  active_count integer;
BEGIN
  IF NEW.archived_at IS NOT NULL THEN
    RETURN NEW;
  END IF;
  PERFORM 1 FROM public.companies c WHERE c.id = NEW.company_id FOR UPDATE;
  SELECT count(*) INTO active_count
  FROM public.employees e
  WHERE e.company_id = NEW.company_id
    AND e.archived_at IS NULL
    AND e.id IS DISTINCT FROM NEW.id;
  IF active_count >= 100 THEN
    RAISE EXCEPTION 'active_employee_cap' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.enforce_active_employee_cap() FROM PUBLIC;

CREATE TRIGGER employees_active_cap
  BEFORE INSERT OR UPDATE OF archived_at, company_id ON public.employees
  FOR EACH ROW
  EXECUTE FUNCTION private.enforce_active_employee_cap();

-- Indexes
CREATE INDEX companies_owner_idx ON public.companies (owner_id);
CREATE INDEX branches_company_idx ON public.branches (company_id);
CREATE INDEX departments_branch_idx ON public.departments (company_id, branch_id);
CREATE INDEX employees_company_idx ON public.employees (company_id);
CREATE INDEX employees_code_idx ON public.employees (employee_code);
CREATE INDEX assignments_employee_dates_idx ON public.assignments (company_id, employee_id, active_dates);
CREATE INDEX assignments_branch_idx ON public.assignments (company_id, branch_id);
CREATE INDEX transfers_employee_idx ON public.transfers (company_id, employee_id, effective_on);
CREATE INDEX transfers_pending_idx ON public.transfers (effective_on) WHERE state IN ('pending', 'blocked');
CREATE INDEX schedule_versions_scope_idx ON public.schedule_versions (company_id, branch_id, employee_id, active_dates);
CREATE INDEX exceptions_day_idx ON public.exceptions (company_id, workday);
CREATE INDEX shift_instances_branch_day_idx ON public.shift_instances (company_id, branch_id, workday);
CREATE INDEX shift_instances_employee_day_idx ON public.shift_instances (company_id, employee_id, workday);
CREATE INDEX sessions_branch_idx ON public.sessions (company_id, branch_id);
CREATE INDEX policy_versions_session_idx ON public.policy_versions (company_id, session_id, revision);
CREATE INDEX punch_attempts_employee_idx ON public.punch_attempts (company_id, employee_id, received_at);
CREATE INDEX punches_employee_time_idx ON public.punches (company_id, employee_id, occurred_at);
CREATE INDEX punches_shift_idx ON public.punches (company_id, shift_id, occurred_at);
CREATE INDEX punch_revisions_punch_idx ON public.punch_revisions (company_id, punch_id, revision);
CREATE INDEX intervals_shift_idx ON public.intervals (company_id, shift_id);
CREATE INDEX intervals_open_idx ON public.intervals (company_id, employee_id) WHERE state = 'open';
CREATE INDEX reviews_open_idx ON public.reviews (company_id, shift_id) WHERE status = 'open';
CREATE INDEX operational_days_branch_day_idx ON public.operational_days (company_id, branch_id, workday);
CREATE INDEX alerts_unresolved_idx ON public.alerts (company_id, branch_id) WHERE resolved_at IS NULL;
CREATE INDEX alerts_open_kind_idx ON public.alerts (company_id, kind) WHERE resolved_at IS NULL;
CREATE INDEX audit_events_company_time_idx ON public.audit_events (company_id, event_time);
CREATE INDEX branch_periods_branch_month_idx ON public.branch_periods (company_id, branch_id, month_start);
CREATE INDEX report_runs_latest_idx ON public.report_runs (company_id, filter_key, calculated_at DESC);
CREATE INDEX report_rows_run_idx ON public.report_rows (company_id, run_id, row_no);
CREATE INDEX location_evidence_attempt_idx ON public.location_evidence (company_id, attempt_id);
CREATE INDEX branch_tokens_active_idx ON public.branch_tokens (company_id, branch_id) WHERE revoked_at IS NULL;
