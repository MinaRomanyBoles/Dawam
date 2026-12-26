-- Forward fix: preview every import error, including duplicate codes inside the file.
-- Rollback: restore public.preview_import from 202612240005_rpc.sql.

CREATE OR REPLACE FUNCTION public.preview_import(p_company_id uuid, p_rows jsonb)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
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
  END LOOP;
  IF active_count + incoming > 100 THEN
    errors := errors || jsonb_build_object('row', 0, 'error', 'active_employee_cap');
  END IF;
  RETURN jsonb_build_object('ok', errors = '[]'::jsonb, 'errors', errors, 'preview_key', md5(p_rows::text || p_company_id::text));
END;
$$;

ALTER FUNCTION public.preview_import(uuid,jsonb) SECURITY DEFINER;
ALTER FUNCTION public.preview_import(uuid,jsonb) SET search_path = '';
GRANT EXECUTE ON FUNCTION public.preview_import(uuid,jsonb) TO authenticated;
