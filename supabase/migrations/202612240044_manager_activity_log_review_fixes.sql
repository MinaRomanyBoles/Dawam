-- Migration 044: close manager activity log review findings without reducing audit coverage.
-- This is forward-only; PR #5 and migrations 001-043 remain unchanged.

-- Keep the generic branch trigger so direct table writes remain auditable.
-- Remove the two explicit branch append_audit calls from manage_organization;
-- company creation audit remains explicit because company INSERT has no trigger.
-- Migration 033: Enforce optimistic version checks whenever a branch update
-- specifies verification_radius_m, preventing an absent version from silently
-- overwriting a saved radius while preserving legacy updates that omit it.

CREATE OR REPLACE FUNCTION public.manage_organization(
  p_company_id uuid,
  p_level text,
  p_payload jsonb,
  p_expected_version integer DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid;
  new_id uuid;
  rec record;
  v_branch_id uuid;
  old_br public.branches%ROWTYPE;
  new_br public.branches%ROWTYPE;
  cur_sess public.sessions%ROWTYPE;
  cur_pol public.policy_versions%ROWTYPE;
  v_radius integer;
  v_lat double precision;
  v_lng double precision;
  v_loc_req boolean;
  v_req_qr boolean;
  v_req_loc boolean;
  next_rev integer;
  v_policy_changed boolean;
BEGIN
  IF p_level = 'company' AND p_company_id IS NULL THEN
    uid := (SELECT auth.uid());
    IF uid IS NULL THEN
      RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
    END IF;
    INSERT INTO public.companies (owner_id, name)
    VALUES (uid, p_payload->>'name')
    RETURNING id INTO new_id;
    PERFORM private.append_audit(new_id, uid, 'company', new_id::text, 'create', NULL, NULL, p_payload);
    RETURN jsonb_build_object('id', new_id, 'version', 1);
  END IF;

  uid := private.require_owner(p_company_id);

  IF p_level = 'company' THEN
    UPDATE public.companies
    SET name = coalesce(p_payload->>'name', name),
        archived_at = CASE WHEN p_payload ? 'archived' AND (p_payload->>'archived')::boolean THEN now() ELSE archived_at END,
        version = version + 1,
        updated_at = now()
    WHERE id = p_company_id AND (p_expected_version IS NULL OR version = p_expected_version)
    RETURNING id, version INTO rec;
    IF rec.id IS NULL THEN
      RAISE EXCEPTION 'version_conflict' USING ERRCODE = 'P0001';
    END IF;
    RETURN jsonb_build_object('id', rec.id, 'version', rec.version);

  ELSIF p_level = 'branch' THEN
    IF p_payload ? 'id' THEN
      v_branch_id := (p_payload->>'id')::uuid;
      SELECT * INTO old_br
      FROM public.branches
      WHERE company_id = p_company_id AND id = v_branch_id
      FOR UPDATE;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'version_conflict' USING ERRCODE = 'P0001';
      END IF;

      -- Any branch update carrying verification_radius_m MUST supply an
      -- explicit optimistic expected_version so an unloaded/stale client can
      -- never silently overwrite a saved custom radius (e.g., back to 50).
      IF (p_payload ? 'verification_radius_m') AND p_expected_version IS NULL THEN
        RAISE EXCEPTION 'version_required' USING ERRCODE = 'P0001';
      END IF;

      IF p_expected_version IS NOT NULL AND old_br.version <> p_expected_version THEN
        RAISE EXCEPTION 'version_conflict' USING ERRCODE = 'P0001';
      END IF;

      IF p_payload ? 'verification_radius_m' THEN
        v_radius := private.parse_verification_radius(p_payload->'verification_radius_m');
      ELSE
        v_radius := old_br.verification_radius_m;
      END IF;

      v_lat := CASE WHEN p_payload ? 'latitude' THEN (p_payload->>'latitude')::double precision ELSE old_br.latitude END;
      v_lng := CASE WHEN p_payload ? 'longitude' THEN (p_payload->>'longitude')::double precision ELSE old_br.longitude END;
      v_loc_req := CASE WHEN p_payload ? 'location_required' THEN (p_payload->>'location_required')::boolean ELSE old_br.location_required END;

      UPDATE public.branches
      SET name = coalesce(p_payload->>'name', name),
          latitude = v_lat,
          longitude = v_lng,
          location_required = v_loc_req,
          verification_radius_m = v_radius,
          version = version + 1,
          updated_at = now()
      WHERE company_id = p_company_id AND id = v_branch_id
      RETURNING * INTO new_br;

      v_policy_changed :=
        new_br.verification_radius_m IS DISTINCT FROM old_br.verification_radius_m
        OR new_br.latitude IS DISTINCT FROM old_br.latitude
        OR new_br.longitude IS DISTINCT FROM old_br.longitude
        OR new_br.location_required IS DISTINCT FROM old_br.location_required;

      IF v_policy_changed THEN
        SELECT * INTO cur_sess
        FROM public.sessions
        WHERE company_id = p_company_id
          AND branch_id = v_branch_id
          AND state IN ('active', 'stopped')
        ORDER BY created_at DESC
        LIMIT 1
        FOR UPDATE;

        IF cur_sess.id IS NOT NULL THEN
          cur_pol := private.latest_policy(p_company_id, cur_sess.id);
          v_req_qr := coalesce(cur_pol.requires_qr, false);
          v_req_loc := coalesce(cur_pol.requires_location, false) OR new_br.location_required;

          IF v_req_loc AND (new_br.latitude IS NULL OR new_br.longitude IS NULL) THEN
            RAISE EXCEPTION 'location_required_without_coordinates' USING ERRCODE = '22023';
          END IF;

          SELECT coalesce(max(revision), 0) + 1 INTO next_rev
          FROM public.policy_versions
          WHERE company_id = p_company_id AND session_id = cur_sess.id;

          INSERT INTO public.policy_versions (
            company_id, branch_id, session_id, revision,
            requires_qr, requires_location, lat, lng, verification_radius_m
          ) VALUES (
            p_company_id, v_branch_id, cur_sess.id, next_rev,
            v_req_qr, v_req_loc, new_br.latitude, new_br.longitude, new_br.verification_radius_m
          );
        END IF;
      END IF;
      -- Branch audit is emitted by audit_admin_row_change to cover RPC and direct table writes.

      RETURN jsonb_build_object(
        'id', new_br.id,
        'version', new_br.version,
        'verification_radius_m', new_br.verification_radius_m
      );
    END IF;

    IF p_payload ? 'verification_radius_m' THEN
      v_radius := private.parse_verification_radius(p_payload->'verification_radius_m');
    ELSE
      v_radius := 50;
    END IF;

    INSERT INTO public.branches (
      company_id, name, latitude, longitude, location_required, verification_radius_m
    ) VALUES (
      p_company_id,
      p_payload->>'name',
      (p_payload->>'latitude')::double precision,
      (p_payload->>'longitude')::double precision,
      coalesce((p_payload->>'location_required')::boolean, false),
      v_radius
    ) RETURNING * INTO new_br;
      -- Branch audit is emitted by audit_admin_row_change to cover RPC and direct table writes.

    RETURN jsonb_build_object(
      'id', new_br.id,
      'version', new_br.version,
      'verification_radius_m', new_br.verification_radius_m
    );

  ELSIF p_level = 'department' THEN
    INSERT INTO public.departments (company_id, branch_id, name)
    VALUES (p_company_id, (p_payload->>'branch_id')::uuid, p_payload->>'name')
    RETURNING id INTO new_id;
    RETURN jsonb_build_object('id', new_id, 'version', 1);
  END IF;

  RAISE EXCEPTION 'invalid_level';
END;
$$;

REVOKE ALL ON FUNCTION public.manage_organization(uuid, text, jsonb, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.manage_organization(uuid, text, jsonb, integer) TO authenticated;

-- Preserve session validity in before/after snapshots.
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

-- Preserve the existing company-scoped RLS SELECT contract. Redact at the
-- storage boundary so direct RLS reads cannot bypass the same field policy.
CREATE OR REPLACE FUNCTION private.append_audit(
  p_company_id uuid,
  p_actor uuid,
  p_entity_type text,
  p_entity_key text,
  p_action text,
  p_reason text,
  p_old jsonb,
  p_new jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.audit_events (
    company_id, actor_id, entity_type, entity_key, action, reason, old_values, new_values
  ) VALUES (
    p_company_id, p_actor, p_entity_type, p_entity_key, p_action, p_reason,
    private.audit_redact_jsonb(p_old), private.audit_redact_jsonb(p_new)
  );
END;
$$;

-- Historical audit rows may predate storage-time redaction. Temporarily disable
-- only the append-only row guard while sanitizing those existing JSON snapshots.
ALTER TABLE public.audit_events DISABLE TRIGGER audit_events_append_only;
UPDATE public.audit_events
SET old_values = private.audit_redact_jsonb(old_values),
    new_values = private.audit_redact_jsonb(new_values)
WHERE old_values IS DISTINCT FROM private.audit_redact_jsonb(old_values)
   OR new_values IS DISTINCT FROM private.audit_redact_jsonb(new_values);
ALTER TABLE public.audit_events ENABLE TRIGGER audit_events_append_only;
