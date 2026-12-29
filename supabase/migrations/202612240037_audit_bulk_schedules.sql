-- Atomic bulk schedule save for selected employees. Any failed row rolls back the batch.

CREATE OR REPLACE FUNCTION public.save_schedules_bulk(
  p_company_id uuid,
  p_payload jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  emp text;
  ids jsonb := coalesce(p_payload->'employee_ids', '[]'::jsonb);
  saved integer := 0;
BEGIN
  PERFORM private.require_owner(p_company_id);
  IF jsonb_typeof(ids) <> 'array' OR jsonb_array_length(ids) = 0 THEN
    RAISE EXCEPTION 'employee_required' USING ERRCODE = 'P0001';
  END IF;
  FOR emp IN SELECT jsonb_array_elements_text(ids)
  LOOP
    IF NOT EXISTS (
      SELECT 1
      FROM public.employees e
      WHERE e.company_id = p_company_id
        AND e.id = emp::uuid
    ) THEN
      RAISE EXCEPTION 'employee_scope' USING ERRCODE = 'P0001';
    END IF;
    PERFORM public.save_schedule(
      p_company_id,
      (p_payload - 'employee_ids') || jsonb_build_object('employee_id', emp)
    );
    saved := saved + 1;
  END LOOP;
  RETURN jsonb_build_object('ok', true, 'saved', saved);
END;
$$;

REVOKE ALL ON FUNCTION public.save_schedules_bulk(uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_schedules_bulk(uuid, jsonb) TO authenticated;
