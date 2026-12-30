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

-- The raw table is no longer a client read surface. The RPC below returns
-- company-scoped, redacted fields only; writes remain private append operations.
REVOKE SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER
ON TABLE public.audit_events FROM PUBLIC, anon, authenticated;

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
AS $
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
