-- Phase 2 workflow contracts: reopen revision binding and CSV duration units.

CREATE OR REPLACE FUNCTION private.csv_duration(p_value text)
RETURNS text
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  micros numeric;
  total_minutes integer;
BEGIN
  IF p_value IS NULL OR btrim(p_value) = '' THEN
    RETURN coalesce(p_value, '');
  END IF;
  BEGIN
    micros := p_value::numeric;
  EXCEPTION WHEN others THEN
    RETURN p_value;
  END;
  total_minutes := round(micros / 60000000.0);
  RETURN lpad((total_minutes / 60)::text, 2, '0') || ':' || lpad((total_minutes % 60)::text, 2, '0');
END;
$$;

CREATE OR REPLACE FUNCTION public.export_csv(p_company_id uuid, p_run_id uuid, p_filters jsonb)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  run public.report_runs%ROWTYPE;
  rec record;
  csv text := E'\uFEFF';
  cols text[];
  duration_cols text[] := ARRAY['recorded', 'late', 'gap', 'shortfall', 'before_shift', 'after_shift', 'off_day', 'inside', 'early'];
  k text;
  line text;
  cell text;
BEGIN
  SELECT * INTO run FROM public.report_runs
  WHERE company_id = p_company_id AND id = p_run_id AND status = 'success';
  IF NOT FOUND OR run.filters IS DISTINCT FROM p_filters THEN
    RAISE EXCEPTION 'report_mismatch';
  END IF;
  IF run.report_type = 'punches' THEN
    cols := ARRAY['punch_id', 'employee_code', 'name', 'action', 'occurred_at', 'source'];
  ELSIF run.report_type = 'summary' THEN
    cols := ARRAY['employee_code', 'name', 'recorded', 'late', 'gap', 'shortfall', 'before_shift', 'after_shift', 'off_day'];
  ELSE
    cols := ARRAY['employee_code', 'name', 'workday', 'status', 'partial', 'recorded', 'inside', 'shortfall', 'late', 'early', 'gap', 'before_shift', 'after_shift', 'off_day'];
  END IF;
  SELECT string_agg(private.csv_cell(c), ',' ORDER BY ord) INTO line
  FROM unnest(cols) WITH ORDINALITY AS t(c, ord);
  csv := csv || line || E'\n';
  FOR rec IN
    SELECT payload FROM public.report_rows
    WHERE company_id = p_company_id AND run_id = p_run_id
    ORDER BY row_no
  LOOP
    line := '';
    FOREACH k IN ARRAY cols LOOP
      IF line <> '' THEN line := line || ','; END IF;
      cell := rec.payload->>k;
      IF k = ANY (duration_cols) THEN
        cell := private.csv_duration(cell);
      END IF;
      line := line || private.csv_cell(cell);
    END LOOP;
    csv := csv || line || E'\n';
  END LOOP;
  RETURN csv;
END;
$$;

DROP FUNCTION IF EXISTS public.reopen_month(uuid, uuid, text);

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
  PERFORM private.append_audit(p_company_id, uid, 'period', cl.period_id::text, 'reopen', p_reason, NULL, NULL);
  RETURN jsonb_build_object('ok', true);
END;
$$;

REVOKE ALL ON FUNCTION public.export_csv(uuid, uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.export_csv(uuid, uuid, jsonb) TO authenticated;
REVOKE ALL ON FUNCTION public.reopen_month(uuid, uuid, text, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reopen_month(uuid, uuid, text, integer) TO authenticated;
