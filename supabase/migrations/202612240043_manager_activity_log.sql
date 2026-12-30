-- Manager activity log: safe, company-scoped reads and missing administrative audit coverage.
-- Existing audit_events and append_audit are reused; no historical migration is changed.

CREATE OR REPLACE FUNCTION private.audit_redact_jsonb(p_value jsonb)
RETURNS jsonb
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  item record;
  result jsonb;
BEGIN
  IF p_value IS NULL THEN
    RETURN NULL;
  END IF;

  IF jsonb_typeof(p_value) = 'object' THEN
    result := '{}'::jsonb;
    FOR item IN SELECT key, value FROM jsonb_each(p_value)
    LOOP
      IF lower(item.key) ~ '(pin|token|password|secret|credential|gps|latitude|longitude|location_evidence|challenge|authorization)' THEN
        CONTINUE;
      END IF;
      result := result || jsonb_build_object(
        item.key,
        private.audit_redact_jsonb(item.value)
      );
    END LOOP;
    RETURN result;
  ELSIF jsonb_typeof(p_value) = 'array' THEN
    SELECT coalesce(
      jsonb_agg(private.audit_redact_jsonb(value)),
      '[]'::jsonb
    )
    INTO result
    FROM jsonb_array_elements(p_value);
    RETURN result;
  END IF;

  RETURN p_value;
END;
$$;

REVOKE ALL ON FUNCTION private.audit_redact_jsonb(jsonb) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION private.reject_audit_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  RAISE EXCEPTION 'audit_events_append_only'
    USING ERRCODE = 'P0001';
END;
$$;

DROP TRIGGER IF EXISTS audit_events_append_only ON public.audit_events;
CREATE TRIGGER audit_events_append_only
BEFORE UPDATE OR DELETE ON public.audit_events
FOR EACH ROW EXECUTE FUNCTION private.reject_audit_mutation();
DROP TRIGGER IF EXISTS audit_events_no_truncate ON public.audit_events;
CREATE TRIGGER audit_events_no_truncate
BEFORE TRUNCATE ON public.audit_events
FOR EACH STATEMENT EXECUTE FUNCTION private.reject_audit_mutation();

-- A small generic trigger covers manager-owned tables whose writes previously
-- had no append_audit call. It deliberately omits coordinates and credentials.
CREATE OR REPLACE FUNCTION private.audit_admin_row_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  old_row jsonb;
  new_row jsonb;
  company uuid;
  entity_key text;
  entity_type text := TG_ARGV[0];
  event_action text;
  old_safe jsonb;
  new_safe jsonb;
  event_reason text;
BEGIN
  IF TG_OP <> 'INSERT' THEN
    old_row := to_jsonb(OLD);
  END IF;
  IF TG_OP <> 'DELETE' THEN
    new_row := to_jsonb(NEW);
  END IF;

  IF entity_type = 'company' THEN
    company := coalesce((new_row->>'id')::uuid, (old_row->>'id')::uuid);
  ELSE
    company := coalesce((new_row->>'company_id')::uuid, (old_row->>'company_id')::uuid);
  END IF;
  entity_key := coalesce(new_row->>'id', old_row->>'id');

  IF TG_OP = 'INSERT' THEN
    event_action := 'create';
  ELSIF TG_OP = 'UPDATE' THEN
    event_action := 'update';
  ELSE
    event_action := 'delete';
  END IF;

  IF entity_type = 'company' THEN
    old_safe := old_row - ARRAY['owner_id', 'created_at', 'updated_at', 'version'];
    new_safe := new_row - ARRAY['owner_id', 'created_at', 'updated_at', 'version'];
  ELSIF entity_type = 'branch' THEN
    old_safe := old_row - ARRAY['company_id', 'latitude', 'longitude', 'created_at', 'updated_at'];
    new_safe := new_row - ARRAY['company_id', 'latitude', 'longitude', 'created_at', 'updated_at'];
  ELSIF entity_type = 'department' THEN
    old_safe := old_row - ARRAY['company_id', 'created_at', 'updated_at'];
    new_safe := new_row - ARRAY['company_id', 'created_at', 'updated_at'];
  ELSIF entity_type = 'assignment' THEN
    old_safe := old_row - ARRAY['company_id', 'created_at', 'updated_at', 'version'];
    new_safe := new_row - ARRAY['company_id', 'created_at', 'updated_at', 'version'];
  ELSIF entity_type = 'session' THEN
    old_safe := jsonb_strip_nulls(jsonb_build_object(
      'branch_id', old_row->'branch_id',
      'state', old_row->'state',
      'stopped_at', old_row->'stopped_at',
      'version', old_row->'version'
    ));
    new_safe := jsonb_strip_nulls(jsonb_build_object(
      'branch_id', new_row->'branch_id',
      'state', new_row->'state',
      'stopped_at', new_row->'stopped_at',
      'version', new_row->'version'
    ));
  ELSIF entity_type = 'session_policy' THEN
    old_safe := jsonb_strip_nulls(jsonb_build_object(
      'branch_id', old_row->'branch_id',
      'session_id', old_row->'session_id',
      'revision', old_row->'revision',
      'requires_qr', old_row->'requires_qr',
      'requires_location', old_row->'requires_location',
      'verification_radius_m', old_row->'verification_radius_m'
    ));
    new_safe := jsonb_strip_nulls(jsonb_build_object(
      'branch_id', new_row->'branch_id',
      'session_id', new_row->'session_id',
      'revision', new_row->'revision',
      'requires_qr', new_row->'requires_qr',
      'requires_location', new_row->'requires_location',
      'verification_radius_m', new_row->'verification_radius_m'
    ));
  ELSE
    RAISE EXCEPTION 'unsupported_audit_entity';
  END IF;

  IF entity_type = 'assignment' THEN
    event_reason := coalesce(new_row->>'entry_reason', old_row->>'entry_reason');
  END IF;

  PERFORM private.append_audit(
    company,
    auth.uid(),
    entity_type,
    entity_key,
    event_action,
    event_reason,
    private.audit_redact_jsonb(old_safe),
    private.audit_redact_jsonb(new_safe)
  );

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.audit_admin_row_change() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS audit_company_update ON public.companies;
CREATE TRIGGER audit_company_update
AFTER UPDATE ON public.companies
FOR EACH ROW EXECUTE FUNCTION private.audit_admin_row_change('company');

DROP TRIGGER IF EXISTS audit_branch_changes ON public.branches;
CREATE TRIGGER audit_branch_changes
AFTER INSERT OR UPDATE ON public.branches
FOR EACH ROW EXECUTE FUNCTION private.audit_admin_row_change('branch');

DROP TRIGGER IF EXISTS audit_department_changes ON public.departments;
CREATE TRIGGER audit_department_changes
AFTER INSERT OR UPDATE ON public.departments
FOR EACH ROW EXECUTE FUNCTION private.audit_admin_row_change('department');

DROP TRIGGER IF EXISTS audit_assignment_changes ON public.assignments;
CREATE TRIGGER audit_assignment_changes
AFTER INSERT OR UPDATE ON public.assignments
FOR EACH ROW EXECUTE FUNCTION private.audit_admin_row_change('assignment');

DROP TRIGGER IF EXISTS audit_session_changes ON public.sessions;
CREATE TRIGGER audit_session_changes
AFTER INSERT OR UPDATE ON public.sessions
FOR EACH ROW EXECUTE FUNCTION private.audit_admin_row_change('session');

DROP TRIGGER IF EXISTS audit_session_policy_changes ON public.policy_versions;
CREATE TRIGGER audit_session_policy_changes
AFTER INSERT ON public.policy_versions
FOR EACH ROW EXECUTE FUNCTION private.audit_admin_row_change('session_policy');

-- Preserve the existing RLS-scoped SELECT contract. The Manager UI uses the
-- redacted RPC; direct client writes remain unavailable and append-only triggers
-- protect the history even from privileged write paths.
REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER
ON TABLE public.audit_events FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.audit_events TO authenticated;

CREATE INDEX IF NOT EXISTS audit_events_company_time_id_idx
  ON public.audit_events (company_id, event_time DESC, id DESC);
CREATE INDEX IF NOT EXISTS audit_events_company_actor_time_idx
  ON public.audit_events (company_id, actor_id, event_time DESC, id DESC);
CREATE INDEX IF NOT EXISTS audit_events_company_entity_time_idx
  ON public.audit_events (company_id, entity_type, event_time DESC, id DESC);
CREATE INDEX IF NOT EXISTS audit_events_company_action_time_idx
  ON public.audit_events (company_id, action, event_time DESC, id DESC);
CREATE INDEX IF NOT EXISTS audit_events_company_entity_key_time_idx
  ON public.audit_events (company_id, entity_key, event_time DESC, id DESC);

-- Replace the existing employee RPC only to capture safe before/after values.
-- Its signature and response (including one-time PIN handoff) remain unchanged.
CREATE OR REPLACE FUNCTION public.save_employee(
  p_company_id uuid,
  p_payload jsonb,
  p_expected_version integer DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  emp_id uuid;
  code text;
  pin text;
  rec record;
  old_values jsonb;
  new_values jsonb;
BEGIN
  IF p_payload ? 'id' THEN
    emp_id := (p_payload->>'id')::uuid;
    SELECT jsonb_build_object(
      'employee_code', e.employee_code,
      'name', e.name,
      'archived_at', e.archived_at
    )
    INTO old_values
    FROM public.employees e
    WHERE e.company_id = p_company_id AND e.id = emp_id
    FOR UPDATE;

    UPDATE public.employees
    SET name = coalesce(p_payload->>'name', name),
        archived_at = CASE
          WHEN p_payload ? 'archived' AND (p_payload->>'archived')::boolean THEN now()
          WHEN p_payload ? 'archived' AND NOT (p_payload->>'archived')::boolean THEN NULL
          ELSE archived_at
        END,
        version = version + 1,
        updated_at = now()
    WHERE company_id = p_company_id AND id = emp_id
      AND (p_expected_version IS NULL OR version = p_expected_version)
    RETURNING id, employee_code, name, archived_at, version INTO rec;
    IF rec.id IS NULL THEN RAISE EXCEPTION 'version_conflict'; END IF;

    new_values := jsonb_build_object(
      'employee_code', rec.employee_code,
      'name', rec.name,
      'archived_at', rec.archived_at
    );
    PERFORM private.append_audit(
      p_company_id, uid, 'employee', emp_id::text, 'update', NULL,
      old_values, new_values
    );
    RETURN jsonb_build_object(
      'id', rec.id,
      'employee_code', rec.employee_code,
      'version', rec.version
    );
  END IF;

  code := coalesce(nullif(p_payload->>'employee_code', ''), private.random_employee_code());
  pin := private.random_pin();
  INSERT INTO public.employees (company_id, employee_code, name)
  VALUES (p_company_id, code, p_payload->>'name')
  RETURNING id INTO emp_id;
  INSERT INTO public.employee_secrets (company_id, employee_id, pin_hash, credential_version)
  VALUES (p_company_id, emp_id, private.hash_pin(pin), 1);
  IF p_payload ? 'branch_id' THEN
    INSERT INTO public.assignments (company_id, employee_id, branch_id, department_id, active_dates, entry_reason)
    VALUES (
      p_company_id, emp_id, (p_payload->>'branch_id')::uuid,
      (p_payload->>'department_id')::uuid,
      daterange(coalesce((p_payload->>'start_on')::date, private.cairo_date(now())), NULL, '[)'),
      'hire'
    );
  END IF;
  PERFORM private.append_audit(
    p_company_id, uid, 'employee', emp_id::text, 'create', NULL, NULL,
    jsonb_build_object('employee_code', code, 'name', p_payload->>'name')
  );
  RETURN jsonb_build_object(
    'id', emp_id, 'employee_code', code, 'pin', pin, 'version', 1
  );
END;
$$;

REVOKE ALL ON FUNCTION public.save_employee(uuid, jsonb, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_employee(uuid, jsonb, integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.resolve_review(
  p_company_id uuid,
  p_review_id uuid,
  p_decision jsonb,
  p_reason text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  rv public.reviews%ROWTYPE;
  sh public.shift_instances%ROWTYPE;
  old_values jsonb;
  new_values jsonb;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO rv FROM public.reviews
  WHERE company_id = p_company_id AND id = p_review_id AND status = 'open'
  FOR UPDATE;
  IF rv.id IS NULL THEN
    RAISE EXCEPTION 'not_found';
  END IF;
  old_values := jsonb_build_object('status', rv.status, 'decision', rv.decision);
  SELECT * INTO sh FROM public.shift_instances WHERE company_id = p_company_id AND id = rv.shift_id;
  PERFORM private.lock_branch_month(p_company_id, sh.branch_id, sh.workday, NULL);
  UPDATE public.reviews
  SET status = 'decided', decision = p_decision, decided_by = uid, decided_at = now(), reason = p_reason
  WHERE company_id = p_company_id AND id = p_review_id AND status = 'open'
  RETURNING * INTO rv;
  PERFORM private.rebuild_shift(p_company_id, rv.shift_id);
  PERFORM private.bump_period(p_company_id, sh.branch_id, sh.workday);
  new_values := jsonb_build_object('status', rv.status, 'decision', rv.decision);
  PERFORM private.append_audit(
    p_company_id, uid, 'review', p_review_id::text, 'resolve', p_reason,
    private.audit_redact_jsonb(old_values),
    private.audit_redact_jsonb(new_values)
  );
  RETURN jsonb_build_object('id', rv.id, 'status', 'decided');
END;
$$;

CREATE OR REPLACE FUNCTION public.close_month(
  p_company_id uuid,
  p_branch_id uuid,
  p_month_start date,
  p_expected_version bigint
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  chk jsonb;
  per public.branch_periods%ROWTYPE;
  rev integer;
  snap jsonb;
  cid uuid;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO per FROM public.branch_periods
  WHERE company_id = p_company_id AND branch_id = p_branch_id AND month_start = p_month_start
  FOR UPDATE;
  IF per.id IS NULL THEN
    RAISE EXCEPTION 'period_missing' USING ERRCODE = 'P0001';
  END IF;
  IF per.state = 'closed' THEN
    RAISE EXCEPTION 'already_closed' USING ERRCODE = 'P0001';
  END IF;
  IF per.source_version IS DISTINCT FROM p_expected_version THEN
    RAISE EXCEPTION 'version_conflict';
  END IF;
  chk := public.check_close(p_company_id, p_branch_id, p_month_start);
  IF (chk->>'ok')::boolean IS NOT TRUE THEN
    RETURN chk;
  END IF;
  SELECT coalesce(max(revision), 0) + 1 INTO rev
  FROM public.closures WHERE company_id = p_company_id AND period_id = per.id;
  SELECT jsonb_build_object(
    'days', coalesce(jsonb_agg(to_jsonb(od)), '[]'::jsonb),
    'employees', count(DISTINCT od.employee_id),
    'punches', (
      SELECT count(*)
      FROM public.punches p
      JOIN public.shift_instances s ON s.company_id = p.company_id AND s.id = p.shift_id
      WHERE p.company_id = p_company_id AND s.branch_id = p_branch_id
        AND date_trunc('month', s.workday)::date = p_month_start
    )
  ) INTO snap
  FROM public.operational_days od
  WHERE od.company_id = p_company_id AND od.branch_id = p_branch_id
    AND date_trunc('month', od.workday)::date = p_month_start;
  INSERT INTO public.closures (company_id, period_id, revision, source_version, closed_by, snapshot)
  VALUES (p_company_id, per.id, rev, per.source_version, uid, snap)
  RETURNING id INTO cid;
  UPDATE public.branch_periods SET state = 'closed' WHERE company_id = p_company_id AND id = per.id;
  PERFORM private.append_audit(
    p_company_id, uid, 'period', per.id::text, 'close', NULL,
    jsonb_build_object('state', per.state, 'source_version', per.source_version),
    jsonb_build_object('state', 'closed', 'source_version', per.source_version, 'revision', rev)
  );
  RETURN jsonb_build_object('ok', true, 'closure_id', cid, 'revision', rev, 'source_version', per.source_version);
END;
$$;

CREATE OR REPLACE FUNCTION public.reopen_month(
  p_company_id uuid,
  p_closure_id uuid,
  p_reason text,
  p_expected_revision integer DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  cl public.closures%ROWTYPE;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  IF length(btrim(coalesce(p_reason, ''))) = 0 THEN
    RAISE EXCEPTION 'reason_required';
  END IF;
  SELECT * INTO cl FROM public.closures
  WHERE company_id = p_company_id AND id = p_closure_id AND reopened_at IS NULL;
  IF cl.id IS NULL THEN
    RAISE EXCEPTION 'closure_inactive';
  END IF;
  IF p_expected_revision IS NOT NULL AND cl.revision IS DISTINCT FROM p_expected_revision THEN
    RAISE EXCEPTION 'closure_stale';
  END IF;
  UPDATE public.closures
  SET reopened_by = uid, reopened_at = now(), reopen_reason = p_reason
  WHERE company_id = p_company_id AND id = p_closure_id AND reopened_at IS NULL
  RETURNING * INTO cl;
  IF cl.id IS NULL THEN
    RAISE EXCEPTION 'closure_inactive';
  END IF;
  UPDATE public.branch_periods SET state = 'open', source_version = source_version + 1
  WHERE company_id = p_company_id AND id = cl.period_id;
  PERFORM private.append_audit(
    p_company_id, uid, 'period', cl.period_id::text, 'reopen', p_reason,
    jsonb_build_object('state', 'closed', 'revision', cl.revision),
    jsonb_build_object('state', 'open', 'revision', cl.revision)
  );
  RETURN jsonb_build_object('ok', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.save_schedule(
  p_company_id uuid,
  p_payload jsonb,
  p_expected_version integer DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  new_id uuid;
  start_on date := (p_payload->>'start_on')::date;
  end_on date := (p_payload->>'end_on')::date;
  payload_branch uuid := NULLIF(p_payload->>'branch_id', '')::uuid;
  emp uuid := NULLIF(p_payload->>'employee_id', '')::uuid;
  stored_branch uuid;
  branch uuid := payload_branch;
  assigned_branch uuid;
  rec record;
  existing public.schedule_versions%ROWTYPE;
  next_start date;
  d date;
  lock_branch uuid;
  lock_end date;
  old_values jsonb;
  new_values jsonb;
BEGIN
  IF start_on IS NULL THEN
    RAISE EXCEPTION 'invalid_start' USING ERRCODE = 'P0001';
  END IF;
  IF p_payload ? 'employee_id'
     AND jsonb_typeof(p_payload->'employee_id') = 'string'
     AND btrim(p_payload->>'employee_id') = '' THEN
    RAISE EXCEPTION 'employee_required' USING ERRCODE = 'P0001';
  END IF;
  IF p_payload ? 'branch_id'
     AND jsonb_typeof(p_payload->'branch_id') = 'string'
     AND btrim(p_payload->>'branch_id') = '' THEN
    RAISE EXCEPTION 'branch_required' USING ERRCODE = 'P0001';
  END IF;
  IF emp IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.employees e
      WHERE e.company_id = p_company_id AND e.id = emp
    ) THEN
      RAISE EXCEPTION 'employee_scope' USING ERRCODE = 'P0001';
    END IF;
    SELECT a.branch_id INTO assigned_branch
    FROM public.assignments a
    WHERE a.company_id = p_company_id
      AND a.employee_id = emp
      AND a.active_dates @> start_on
    LIMIT 1;
    IF assigned_branch IS NULL THEN
      RAISE EXCEPTION 'employee_unassigned' USING ERRCODE = 'P0001';
    END IF;
    IF payload_branch IS NOT NULL AND payload_branch IS DISTINCT FROM assigned_branch THEN
      RAISE EXCEPTION 'employee_branch_mismatch' USING ERRCODE = 'P0001';
    END IF;
    branch := assigned_branch;
    stored_branch := NULL;
  ELSIF payload_branch IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.branches b
      WHERE b.company_id = p_company_id AND b.id = payload_branch
    ) THEN
      RAISE EXCEPTION 'branch_scope' USING ERRCODE = 'P0001';
    END IF;
    stored_branch := payload_branch;
  ELSE
    stored_branch := NULL;
  END IF;
  lock_branch := branch;

  SELECT min(lower(sv.active_dates)) INTO next_start
  FROM public.schedule_versions sv
  WHERE sv.company_id = p_company_id
    AND (
      (emp IS NOT NULL AND sv.employee_id = emp)
      OR (
        emp IS NULL
        AND sv.employee_id IS NULL
        AND sv.branch_id IS NOT DISTINCT FROM stored_branch
      )
    )
    AND lower(sv.active_dates) > start_on;
  IF end_on IS NULL AND next_start IS NOT NULL THEN
    end_on := next_start;
  END IF;
  IF end_on IS NOT NULL AND next_start IS NOT NULL AND end_on > next_start THEN
    RAISE EXCEPTION 'schedule_conflict' USING ERRCODE = 'P0001';
  END IF;

  SELECT coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', sv.id,
        'active_dates', sv.active_dates,
        'week_pattern', sv.week_pattern
      )
      ORDER BY lower(sv.active_dates)
    ),
    '[]'::jsonb
  )
  INTO old_values
  FROM public.schedule_versions sv
  WHERE sv.company_id = p_company_id
    AND (
      (emp IS NOT NULL AND sv.employee_id = emp)
      OR (
        emp IS NULL
        AND sv.employee_id IS NULL
        AND sv.branch_id IS NOT DISTINCT FROM stored_branch
      )
    )
    AND sv.active_dates && daterange(start_on, end_on, '[)');

  FOR existing IN
    SELECT * FROM public.schedule_versions
    WHERE company_id = p_company_id
      AND (
        (emp IS NOT NULL AND employee_id = emp)
        OR (
          emp IS NULL
          AND employee_id IS NULL
          AND branch_id IS NOT DISTINCT FROM stored_branch
        )
      )
      AND active_dates && daterange(start_on, end_on, '[)')
    ORDER BY lower(active_dates)
  LOOP
    IF lower(existing.active_dates) = start_on THEN
      RAISE EXCEPTION 'schedule_conflict' USING ERRCODE = 'P0001';
    END IF;
    IF lower(existing.active_dates) > start_on THEN
      CONTINUE;
    END IF;
    IF upper(existing.active_dates) IS NULL OR upper(existing.active_dates) > start_on THEN
      UPDATE public.schedule_versions
      SET active_dates = daterange(lower(existing.active_dates), start_on, '[)')
      WHERE company_id = p_company_id AND id = existing.id;
    END IF;
  END LOOP;

  IF lock_branch IS NULL THEN
    FOR rec IN SELECT b.id FROM public.branches b WHERE b.company_id = p_company_id AND b.archived_at IS NULL LOOP
      lock_end := private.schedule_lock_end(p_company_id, rec.id, start_on, end_on);
      d := start_on;
      WHILE d < lock_end LOOP
        PERFORM private.lock_branch_month(p_company_id, rec.id, d, NULL);
        d := (date_trunc('month', d) + interval '1 month')::date;
      END LOOP;
    END LOOP;
  ELSE
    lock_end := private.schedule_lock_end(p_company_id, lock_branch, start_on, end_on);
    d := start_on;
    WHILE d < lock_end LOOP
      PERFORM private.lock_branch_month(p_company_id, lock_branch, d, p_expected_version);
      d := (date_trunc('month', d) + interval '1 month')::date;
    END LOOP;
  END IF;

  INSERT INTO public.schedule_versions (
    company_id, branch_id, employee_id, active_dates, week_pattern, timezone
  ) VALUES (
    p_company_id, stored_branch, emp,
    daterange(start_on, end_on, '[)'), p_payload->'week_pattern', 'Africa/Cairo'
  ) RETURNING id INTO new_id;

  IF lock_branch IS NULL THEN
    FOR rec IN SELECT b.id FROM public.branches b WHERE b.company_id = p_company_id AND b.archived_at IS NULL LOOP
      lock_end := private.schedule_lock_end(p_company_id, rec.id, start_on, end_on);
      d := start_on;
      WHILE d < lock_end LOOP
        PERFORM private.bump_period(p_company_id, rec.id, d);
        d := (date_trunc('month', d) + interval '1 month')::date;
      END LOOP;
    END LOOP;
  ELSE
    lock_end := private.schedule_lock_end(p_company_id, lock_branch, start_on, end_on);
    d := start_on;
    WHILE d < lock_end LOOP
      PERFORM private.bump_period(p_company_id, lock_branch, d);
      d := (date_trunc('month', d) + interval '1 month')::date;
    END LOOP;
  END IF;

  FOR rec IN
    SELECT s.id, s.company_id
    FROM public.shift_instances s
    WHERE s.company_id = p_company_id
      AND s.workday >= start_on
      AND (end_on IS NULL OR s.workday < end_on)
      AND (emp IS NULL OR s.employee_id = emp)
      AND (stored_branch IS NULL OR s.branch_id = stored_branch)
      AND NOT private.period_is_closed(s.company_id, s.branch_id, s.workday)
  LOOP
    PERFORM private.reclassify_open_shift(rec.company_id, rec.id);
    PERFORM private.rebuild_shift(rec.company_id, rec.id);
  END LOOP;

  new_values := jsonb_build_object(
    'id', new_id,
    'branch_id', stored_branch,
    'employee_id', emp,
    'active_dates', daterange(start_on, end_on, '[)'),
    'week_pattern', p_payload->'week_pattern'
  );
  PERFORM private.append_audit(
    p_company_id, uid, 'schedule', new_id::text, 'save', NULL,
    old_values, new_values
  );
  RETURN jsonb_build_object('id', new_id, 'start_on', start_on, 'end_on', end_on);
END;
$$;


REVOKE ALL ON FUNCTION public.resolve_review(uuid, uuid, jsonb, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.resolve_review(uuid, uuid, jsonb, text) TO authenticated;
REVOKE ALL ON FUNCTION public.close_month(uuid, uuid, date, bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.close_month(uuid, uuid, date, bigint) TO authenticated;
REVOKE ALL ON FUNCTION public.reopen_month(uuid, uuid, text, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reopen_month(uuid, uuid, text, integer) TO authenticated;
REVOKE ALL ON FUNCTION public.save_schedule(uuid, jsonb, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_schedule(uuid, jsonb, integer) TO authenticated;


CREATE OR REPLACE FUNCTION public.amend_punch(
  p_company_id uuid,
  p_punch_id uuid,
  p_expected_version integer,
  p_action text,
  p_occurred_at timestamptz,
  p_voided boolean,
  p_reason text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  p public.punches%ROWTYPE;
  sh public.shift_instances%ROWTYPE;
  rev integer;
  current_action text;
  current_occurred_at timestamptz;
  current_voided boolean;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO p FROM public.punches WHERE company_id = p_company_id AND id = p_punch_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'punch_not_found' USING ERRCODE = 'P0001';
  END IF;
  SELECT pr.effective_action, pr.occurred_at, pr.voided
  INTO current_action, current_occurred_at, current_voided
  FROM public.punch_revisions pr
  WHERE pr.company_id = p_company_id AND pr.punch_id = p_punch_id
  ORDER BY pr.revision DESC
  LIMIT 1;
  current_action := coalesce(current_action, p.action);
  current_occurred_at := coalesce(current_occurred_at, p.occurred_at);
  current_voided := coalesce(current_voided, false);
  IF p.version IS DISTINCT FROM p_expected_version THEN
    RAISE EXCEPTION 'version_conflict' USING ERRCODE = 'P0001';
  END IF;
  SELECT * INTO sh FROM public.shift_instances WHERE company_id = p_company_id AND id = p.shift_id;
  PERFORM private.assert_shift_correction(sh, coalesce(p_occurred_at, p.occurred_at));
  PERFORM private.bump_period(p_company_id, sh.branch_id, sh.workday);
  SELECT coalesce(max(revision), 0) + 1 INTO rev
  FROM public.punch_revisions WHERE company_id = p_company_id AND punch_id = p_punch_id;
  INSERT INTO public.punch_revisions (
    company_id, punch_id, revision, effective_action, occurred_at, shift_id, voided, reason, actor_id
  ) VALUES (
    p_company_id, p_punch_id, rev, coalesce(p_action, p.action), coalesce(p_occurred_at, p.occurred_at),
    p.shift_id, coalesce(p_voided, false), p_reason, uid
  );
  UPDATE public.punches SET version = version + 1 WHERE company_id = p_company_id AND id = p_punch_id;
  PERFORM private.rebuild_shift(p_company_id, p.shift_id);
  PERFORM private.append_audit(
    p_company_id, uid, 'punch', p_punch_id::text, 'amend', p_reason,
    jsonb_build_object(
      'action', current_action,
      'occurred_at', current_occurred_at,
      'voided', current_voided,
      'revision', rev - 1
    ),
    jsonb_build_object(
      'action', coalesce(p_action, p.action),
      'occurred_at', coalesce(p_occurred_at, p.occurred_at),
      'voided', coalesce(p_voided, false),
      'revision', rev
    )
  );
  RETURN jsonb_build_object(
    'punch_id', p_punch_id,
    'revision', rev,
    'version', p.version + 1,
    'occurred_at', coalesce(p_occurred_at, p.occurred_at),
    'workday', sh.workday
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.list_audit_events(
  p_company_id uuid,
  p_from timestamptz DEFAULT NULL,
  p_to timestamptz DEFAULT NULL,
  p_actor_id uuid DEFAULT NULL,
  p_entity_type text DEFAULT NULL,
  p_action text DEFAULT NULL,
  p_entity_key text DEFAULT NULL,
  p_search text DEFAULT NULL,
  p_before_event_time timestamptz DEFAULT NULL,
  p_before_id uuid DEFAULT NULL,
  p_limit integer DEFAULT 30
)
RETURNS TABLE (
  id uuid,
  actor_id uuid,
  actor_name text,
  entity_type text,
  entity_key text,
  action text,
  reason text,
  old_values jsonb,
  new_values jsonb,
  event_time timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  safe_search text := nullif(btrim(p_search), '');
  safe_entity_key text := nullif(btrim(p_entity_key), '');
  page_size integer := least(greatest(coalesce(p_limit, 30), 1), 100);
BEGIN
  PERFORM private.require_owner(p_company_id);

  RETURN QUERY
  SELECT
    ae.id,
    ae.actor_id,
    coalesce(
      nullif(btrim(au.raw_user_meta_data->>'full_name'), ''),
      nullif(btrim(au.raw_user_meta_data->>'name'), ''),
      'Manager'
    )::text,
    ae.entity_type,
    ae.entity_key,
    ae.action,
    left(ae.reason, 500),
    private.audit_redact_jsonb(ae.old_values),
    private.audit_redact_jsonb(ae.new_values),
    ae.event_time
  FROM public.audit_events ae
  LEFT JOIN auth.users au ON au.id = ae.actor_id
  WHERE ae.company_id = p_company_id
    AND (p_from IS NULL OR ae.event_time >= p_from)
    AND (p_to IS NULL OR ae.event_time < p_to)
    AND (p_actor_id IS NULL OR ae.actor_id = p_actor_id)
    AND (nullif(btrim(p_entity_type), '') IS NULL OR ae.entity_type = btrim(p_entity_type))
    AND (nullif(btrim(p_action), '') IS NULL OR ae.action = btrim(p_action))
    AND (
      safe_entity_key IS NULL
      OR ae.entity_key = safe_entity_key
    )
    AND (
      safe_search IS NULL
      OR position(
        lower(safe_search) in lower(concat_ws(
          ' ',
          ae.entity_type,
          ae.entity_key,
          ae.action,
          coalesce(ae.reason, ''),
          coalesce(private.audit_redact_jsonb(ae.old_values)::text, ''),
          coalesce(private.audit_redact_jsonb(ae.new_values)::text, ''),
          coalesce(au.raw_user_meta_data->>'full_name', ''),
          coalesce(au.raw_user_meta_data->>'name', '')
        ))
      ) > 0
    )
    AND (
      p_before_event_time IS NULL
      OR (
        p_before_id IS NOT NULL
        AND (ae.event_time, ae.id) < (p_before_event_time, p_before_id)
      )
    )
  ORDER BY ae.event_time DESC, ae.id DESC
  LIMIT page_size;
END;
$$;

REVOKE ALL ON FUNCTION public.list_audit_events(
  uuid, timestamptz, timestamptz, uuid, text, text, text, text, timestamptz, uuid, integer
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_audit_events(
  uuid, timestamptz, timestamptz, uuid, text, text, text, text, timestamptz, uuid, integer
) TO authenticated;
