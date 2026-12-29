-- Phase 1/2 follow-up: server-side import default branch and labeled alerts.
-- Forward-only. Do not edit applied migrations 001-037.

DROP FUNCTION IF EXISTS public.preview_import(uuid, jsonb);
DROP FUNCTION IF EXISTS public.commit_import(uuid, jsonb, text);

CREATE OR REPLACE FUNCTION public.preview_import(
  p_company_id uuid,
  p_rows jsonb,
  p_default_branch_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  errors jsonb := '[]'::jsonb;
  r jsonb;
  i integer := 0;
  active_count integer;
  incoming integer := 0;
  seen text[] := ARRAY[]::text[];
  code text;
  branch uuid;
  dept uuid;
  dept_branch uuid;
BEGIN
  SELECT count(*) INTO active_count FROM public.employees WHERE company_id = p_company_id AND archived_at IS NULL;
  FOR r IN SELECT value FROM jsonb_array_elements(p_rows) LOOP
    i := i + 1;
    incoming := incoming + 1;
    IF length(btrim(coalesce(r->>'name', ''))) = 0 THEN
      errors := errors || jsonb_build_object('row', i, 'error', 'name_required');
    END IF;
    code := nullif(btrim(coalesce(r->>'employee_code', '')), '');
    IF code IS NOT NULL THEN
      IF code = ANY (seen) THEN
        errors := errors || jsonb_build_object('row', i, 'error', 'duplicate_in_file');
      ELSE
        seen := seen || code;
      END IF;
      IF EXISTS (SELECT 1 FROM public.employees e WHERE e.employee_code = code) THEN
        errors := errors || jsonb_build_object('row', i, 'error', 'employee_code_taken');
      END IF;
    END IF;
    branch := private.resolve_import_branch(p_company_id, r, p_default_branch_id);
    IF branch IS NULL THEN
      errors := errors || jsonb_build_object('row', i, 'error', 'branch_required');
    END IF;
    dept := NULL;
    IF nullif(btrim(coalesce(r->>'department_id', '')), '') IS NOT NULL THEN
      BEGIN
        dept := (r->>'department_id')::uuid;
      EXCEPTION WHEN invalid_text_representation THEN
        dept := NULL;
        errors := errors || jsonb_build_object('row', i, 'error', 'department_invalid');
      END;
    ELSIF nullif(btrim(coalesce(r->>'department_name', r->>'department', '')), '') IS NOT NULL THEN
      SELECT d.id INTO dept
      FROM public.departments d
      WHERE d.company_id = p_company_id
        AND d.archived_at IS NULL
        AND lower(btrim(d.name)) = lower(btrim(coalesce(r->>'department_name', r->>'department')))
        AND (branch IS NULL OR d.branch_id = branch)
      LIMIT 1;
      IF dept IS NULL THEN
        errors := errors || jsonb_build_object('row', i, 'error', 'department_mismatch');
      END IF;
    END IF;
    IF dept IS NOT NULL THEN
      SELECT d.branch_id INTO dept_branch
      FROM public.departments d
      WHERE d.company_id = p_company_id AND d.id = dept AND d.archived_at IS NULL;
      IF dept_branch IS NULL OR (branch IS NOT NULL AND dept_branch IS DISTINCT FROM branch) THEN
        errors := errors || jsonb_build_object('row', i, 'error', 'department_mismatch');
      END IF;
    END IF;
  END LOOP;
  IF active_count + incoming > 100 THEN
    errors := errors || jsonb_build_object('row', 0, 'error', 'active_employee_cap');
  END IF;
  RETURN jsonb_build_object(
    'ok', errors = '[]'::jsonb,
    'errors', errors,
    'preview_key', md5(p_rows::text || p_company_id::text || coalesce(p_default_branch_id::text, ''))
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.commit_import(
  p_company_id uuid,
  p_rows jsonb,
  p_preview_key text,
  p_default_branch_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  preview jsonb;
  r jsonb;
  created jsonb := '[]'::jsonb;
  one jsonb;
  resolved jsonb;
  branch uuid;
  dept uuid;
BEGIN
  preview := public.preview_import(p_company_id, p_rows, p_default_branch_id);
  IF preview->>'preview_key' IS DISTINCT FROM p_preview_key OR (preview->>'ok')::boolean IS NOT TRUE THEN
    RETURN preview;
  END IF;
  FOR r IN SELECT value FROM jsonb_array_elements(p_rows) LOOP
    branch := private.resolve_import_branch(p_company_id, r, p_default_branch_id);
    resolved := r || jsonb_build_object('branch_id', branch);
    dept := NULL;
    IF nullif(btrim(coalesce(resolved->>'department_id', '')), '') IS NOT NULL THEN
      dept := (resolved->>'department_id')::uuid;
    ELSIF nullif(btrim(coalesce(resolved->>'department_name', resolved->>'department', '')), '') IS NOT NULL THEN
      SELECT d.id INTO dept
      FROM public.departments d
      WHERE d.company_id = p_company_id
        AND d.branch_id = branch
        AND d.archived_at IS NULL
        AND lower(btrim(d.name)) = lower(btrim(coalesce(r->>'department_name', r->>'department')))
      LIMIT 1;
    END IF;
    IF dept IS NOT NULL THEN
      resolved := resolved || jsonb_build_object('department_id', dept);
    END IF;
    one := public.save_employee(p_company_id, resolved, NULL);
    created := created || (one - 'pin');
  END LOOP;
  RETURN jsonb_build_object('ok', true, 'created', created);
END;
$$;

CREATE OR REPLACE FUNCTION public.list_alert_details(
  p_company_id uuid,
  p_branch_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  result jsonb := '[]'::jsonb;
BEGIN
  PERFORM private.require_owner(p_company_id);
  PERFORM private.recover_due_work(p_company_id);
  SELECT coalesce(jsonb_agg(item ORDER BY item->>'raised_at' DESC), '[]'::jsonb)
    INTO result
  FROM (
    SELECT jsonb_build_object(
      'id', a.id,
      'kind', a.kind,
      'source_key', a.source_key,
      'branch_id', a.branch_id,
      'branch_name', b.name,
      'raised_at', a.raised_at,
      'employee_id', coalesce(sh.employee_id, rsh.employee_id),
      'employee_name', coalesce(e.name, re.name),
      'employee_code', coalesce(e.employee_code, re.employee_code),
      'workday', coalesce(sh.workday, rsh.workday),
      'review_id', coalesce(r.id, rv.id)
    ) AS item
    FROM public.alerts a
    LEFT JOIN public.branches b
      ON b.company_id = a.company_id AND b.id = a.branch_id
    LEFT JOIN public.shift_instances sh
      ON sh.company_id = a.company_id
     AND a.source_key ~ '^shift_end:[0-9a-fA-F-]{36}$'
     AND sh.id = substr(a.source_key, 11)::uuid
    LEFT JOIN public.employees e
      ON e.company_id = a.company_id AND e.id = sh.employee_id
    LEFT JOIN public.reviews r
      ON r.company_id = a.company_id
     AND r.shift_id = sh.id
     AND r.status = 'open'
    LEFT JOIN public.reviews rv
      ON rv.company_id = a.company_id
     AND rv.status = 'open'
     AND rv.source_key = a.source_key
    LEFT JOIN public.shift_instances rsh
      ON rsh.company_id = a.company_id AND rsh.id = rv.shift_id
    LEFT JOIN public.employees re
      ON re.company_id = a.company_id AND re.id = rsh.employee_id
    WHERE a.company_id = p_company_id
      AND a.resolved_at IS NULL
      AND (p_branch_id IS NULL OR a.branch_id = p_branch_id)
    UNION ALL
    SELECT jsonb_build_object(
      'id', 'review-' || rv.id::text,
      'kind', rv.kind,
      'source_key', rv.source_key,
      'branch_id', rsh.branch_id,
      'branch_name', rb.name,
      'raised_at', coalesce(rsh.starts_at, now()),
      'employee_id', rsh.employee_id,
      'employee_name', re.name,
      'employee_code', re.employee_code,
      'workday', rsh.workday,
      'review_id', rv.id
    ) AS item
    FROM public.reviews rv
    JOIN public.shift_instances rsh
      ON rsh.company_id = rv.company_id AND rsh.id = rv.shift_id
    LEFT JOIN public.branches rb
      ON rb.company_id = rsh.company_id AND rb.id = rsh.branch_id
    LEFT JOIN public.employees re
      ON re.company_id = rsh.company_id AND re.id = rsh.employee_id
    WHERE rv.company_id = p_company_id
      AND rv.status = 'open'
      AND (p_branch_id IS NULL OR rsh.branch_id = p_branch_id)
      AND NOT EXISTS (
        SELECT 1
        FROM public.alerts a
        WHERE a.company_id = rv.company_id
          AND a.resolved_at IS NULL
          AND (
            a.source_key = rv.source_key
            OR a.source_key = 'shift_end:' || rv.shift_id::text
          )
      )
  ) labeled;
  RETURN result;
END;
$$;

REVOKE ALL ON FUNCTION public.preview_import(uuid, jsonb, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.preview_import(uuid, jsonb, uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.commit_import(uuid, jsonb, text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.commit_import(uuid, jsonb, text, uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.list_alert_details(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_alert_details(uuid, uuid) TO authenticated;
