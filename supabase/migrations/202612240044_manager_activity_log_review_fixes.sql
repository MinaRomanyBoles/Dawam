-- Migration 044: close audit-log correctness gaps found during independent review.
-- Keep PR #5 and migrations 001-043 immutable; this is a forward-only correction.

-- Branch changes are already audited explicitly by manage_organization().
-- The generic AFTER trigger added in 043 duplicated those same events.
DROP TRIGGER IF EXISTS audit_branch_changes ON public.branches;

-- Include the session validity range in the same safe before/after snapshot.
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
      'validity', old_row->'validity',
      'state', old_row->'state',
      'stopped_at', old_row->'stopped_at',
      'version', old_row->'version'
    ));
    new_safe := jsonb_strip_nulls(jsonb_build_object(
      'branch_id', new_row->'branch_id',
      'validity', new_row->'validity',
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

-- All client audit reads must pass through list_audit_events(), which applies
-- recursive redaction and company ownership checks. RLS remains an additional
-- defense, not a substitute for column/value redaction.
REVOKE SELECT ON TABLE public.audit_events FROM PUBLIC, anon, authenticated;
