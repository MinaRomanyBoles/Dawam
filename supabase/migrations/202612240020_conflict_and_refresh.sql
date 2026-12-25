-- Employee rest/holiday conflicts must match employee-scoped rows, and invalid report filters must keep the last run.

CREATE OR REPLACE FUNCTION private.exception_conflicts_mission(
  p_company_id uuid,
  p_employee_id uuid,
  p_branch_id uuid,
  p_workday date
)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.exceptions e
    WHERE e.company_id = p_company_id
      AND e.workday = p_workday
      AND e.kind IN ('holiday', 'rest')
      AND (
        e.employee_id = p_employee_id
        OR (e.employee_id IS NULL AND e.branch_id IS NULL)
        OR (e.employee_id IS NULL AND e.branch_id IS NOT DISTINCT FROM p_branch_id)
      )
  );
$$;

CREATE OR REPLACE FUNCTION public.refresh_report(
  p_company_id uuid,
  p_report_type text,
  p_filters jsonb,
  p_request_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  run_id uuid;
  n integer := 0;
  versions jsonb;
  rec record;
  kind text := CASE WHEN p_report_type IN ('movements', 'punches') THEN 'punches' ELSE p_report_type END;
  fk text := private.filter_key(kind, coalesce(p_filters, '{}'::jsonb) - 'kind');
  branch_filter uuid;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (SELECT 1 FROM public.report_runs WHERE company_id = p_company_id AND request_id = p_request_id AND status = 'success') THEN
    RETURN public.read_last_report(p_company_id, kind, coalesce(p_filters, '{}'::jsonb) - 'kind');
  END IF;

  BEGIN
    IF p_filters->>'branch_id' IS NOT NULL THEN
      branch_filter := (p_filters->>'branch_id')::uuid;
    END IF;
    IF p_filters->>'employee_id' IS NOT NULL THEN
      PERFORM (p_filters->>'employee_id')::uuid;
    END IF;
    IF p_filters->>'department_id' IS NOT NULL THEN
      PERFORM (p_filters->>'department_id')::uuid;
    END IF;

    SELECT coalesce(jsonb_object_agg(bp.branch_id::text || ':' || bp.month_start::text, bp.source_version), '{}'::jsonb)
      INTO versions
    FROM public.branch_periods bp
    WHERE bp.company_id = p_company_id
      AND (branch_filter IS NULL OR bp.branch_id = branch_filter);

    INSERT INTO public.report_runs (
      company_id, report_type, filters, filter_key, source_versions, initiated_by, request_id, status
    ) VALUES (
      p_company_id, kind, coalesce(p_filters, '{}'::jsonb) - 'kind', fk, versions, uid, p_request_id, 'success'
    ) RETURNING id INTO run_id;

    IF kind = 'punches' THEN
      FOR rec IN
        SELECT ep.punch_id, e.employee_code, e.name, ep.action, ep.occurred_at, ep.source, ep.workday
        FROM private.effective_report_punches(p_company_id) ep
        JOIN public.employees e ON e.company_id = p_company_id AND e.id = ep.employee_id
        LEFT JOIN public.assignments a ON a.company_id = p_company_id AND a.id = ep.assignment_id
        WHERE (p_filters->>'branch_id' IS NULL OR ep.branch_id = (p_filters->>'branch_id')::uuid)
          AND (p_filters->>'employee_id' IS NULL OR ep.employee_id = (p_filters->>'employee_id')::uuid)
          AND (p_filters->>'department_id' IS NULL OR a.department_id = (p_filters->>'department_id')::uuid)
          AND (p_filters->>'from' IS NULL OR coalesce(ep.workday, private.cairo_date(ep.occurred_at)) >= (p_filters->>'from')::date)
          AND (p_filters->>'to' IS NULL OR coalesce(ep.workday, private.cairo_date(ep.occurred_at)) <= (p_filters->>'to')::date)
          AND (p_filters->>'status' IS NULL OR ep.action = p_filters->>'status')
        ORDER BY ep.occurred_at, CASE ep.action WHEN 'IN' THEN 0 ELSE 1 END, ep.punch_id
      LOOP
        n := n + 1;
        INSERT INTO public.report_rows (company_id, run_id, row_no, row_kind, payload)
        VALUES (p_company_id, run_id, n, 'punch', jsonb_build_object(
          'punch_id', rec.punch_id, 'employee_code', rec.employee_code, 'name', rec.name,
          'action', rec.action, 'occurred_at', rec.occurred_at, 'source', rec.source,
          'workday', rec.workday
        ));
      END LOOP;
    ELSIF kind = 'summary' THEN
      FOR rec IN
        SELECT e.employee_code, e.name,
               coalesce(sum(od.recorded), 0) AS recorded,
               coalesce(sum(od.late), 0) AS late,
               coalesce(sum(od.gap), 0) AS gap,
               coalesce(sum(od.shortfall), 0) AS shortfall,
               coalesce(sum(od.after_shift), 0) AS after_shift
        FROM public.operational_days od
        JOIN public.employees e ON e.company_id = od.company_id AND e.id = od.employee_id
        LEFT JOIN public.assignments a ON a.company_id = od.company_id AND a.employee_id = od.employee_id AND a.active_dates @> od.workday
        WHERE od.company_id = p_company_id
          AND (p_filters->>'branch_id' IS NULL OR od.branch_id = (p_filters->>'branch_id')::uuid)
          AND (p_filters->>'employee_id' IS NULL OR od.employee_id = (p_filters->>'employee_id')::uuid)
          AND (p_filters->>'department_id' IS NULL OR a.department_id = (p_filters->>'department_id')::uuid)
          AND (p_filters->>'from' IS NULL OR od.workday >= (p_filters->>'from')::date)
          AND (p_filters->>'to' IS NULL OR od.workday <= (p_filters->>'to')::date)
          AND (p_filters->>'status' IS NULL OR od.status = p_filters->>'status')
        GROUP BY e.employee_code, e.name
        ORDER BY e.employee_code
      LOOP
        n := n + 1;
        INSERT INTO public.report_rows (company_id, run_id, row_no, row_kind, payload)
        VALUES (p_company_id, run_id, n, 'summary', jsonb_build_object(
          'employee_code', rec.employee_code, 'name', rec.name,
          'recorded', rec.recorded, 'late', rec.late, 'gap', rec.gap,
          'shortfall', rec.shortfall, 'after_shift', rec.after_shift
        ));
      END LOOP;
    ELSE
      FOR rec IN
        SELECT od.*, e.employee_code, e.name
        FROM public.operational_days od
        JOIN public.employees e ON e.company_id = od.company_id AND e.id = od.employee_id
        LEFT JOIN public.assignments a ON a.company_id = od.company_id AND a.employee_id = od.employee_id AND a.active_dates @> od.workday
        WHERE od.company_id = p_company_id
          AND (p_filters->>'branch_id' IS NULL OR od.branch_id = (p_filters->>'branch_id')::uuid)
          AND (p_filters->>'employee_id' IS NULL OR od.employee_id = (p_filters->>'employee_id')::uuid)
          AND (p_filters->>'department_id' IS NULL OR a.department_id = (p_filters->>'department_id')::uuid)
          AND (p_filters->>'from' IS NULL OR od.workday >= (p_filters->>'from')::date)
          AND (p_filters->>'to' IS NULL OR od.workday <= (p_filters->>'to')::date)
          AND (p_filters->>'status' IS NULL OR od.status = p_filters->>'status')
        ORDER BY od.workday, e.employee_code, od.shift_id
      LOOP
        n := n + 1;
        INSERT INTO public.report_rows (company_id, run_id, row_no, row_kind, payload)
        VALUES (p_company_id, run_id, n, 'day', jsonb_build_object(
          'employee_code', rec.employee_code, 'name', rec.name, 'workday', rec.workday,
          'status', rec.status, 'partial', rec.partial, 'recorded', rec.recorded,
          'inside', rec.inside, 'shortfall', rec.shortfall, 'late', rec.late, 'early', rec.early, 'gap', rec.gap,
          'after_shift', rec.after_shift
        ));
      END LOOP;
    END IF;

    UPDATE public.report_runs SET row_count = n, calculated_at = now() WHERE company_id = p_company_id AND id = run_id;
    RETURN jsonb_build_object('ok', true, 'run_id', run_id, 'row_count', n, 'calculated_at', now());
  EXCEPTION WHEN OTHERS THEN
    RETURN jsonb_build_object('ok', false, 'error', 'refresh_failed', 'kept_previous', true);
  END;
END;
$$;

GRANT EXECUTE ON FUNCTION public.refresh_report(uuid, text, jsonb, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION private.exception_conflicts_mission(uuid, uuid, uuid, date) TO postgres, service_role;
