-- Configurable per-branch GPS verification radius (default 50m).
-- Forward-only migration after 031. Preserves all historical punches,
-- evidence, audit records, reports, closures, and replay receipts.

ALTER TABLE public.branches
  ADD COLUMN IF NOT EXISTS verification_radius_m integer NOT NULL DEFAULT 50;

UPDATE public.branches
SET verification_radius_m = 50
WHERE verification_radius_m IS NULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'branches_verification_radius_chk'
      AND conrelid = 'public.branches'::regclass
  ) THEN
    ALTER TABLE public.branches
      ADD CONSTRAINT branches_verification_radius_chk
      CHECK (verification_radius_m > 0 AND verification_radius_m <= 2147483647);
  END IF;
END;
$$;

ALTER TABLE public.policy_versions
  ADD COLUMN IF NOT EXISTS verification_radius_m integer NOT NULL DEFAULT 50;

UPDATE public.policy_versions
SET verification_radius_m = 50
WHERE verification_radius_m IS NULL;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'policy_versions_verification_radius_chk'
      AND conrelid = 'public.policy_versions'::regclass
  ) THEN
    ALTER TABLE public.policy_versions
      ADD CONSTRAINT policy_versions_verification_radius_chk
      CHECK (verification_radius_m > 0 AND verification_radius_m <= 2147483647);
  END IF;
END;
$$;

-- Strict parser for positive whole-meter verification radii.
-- Accepts JSON integer or string with Western or Arabic/Eastern-Arabic digits.
-- Rejects null, blank, zero, negative, fractional, nonnumeric, or int32 overflow.
CREATE OR REPLACE FUNCTION private.parse_verification_radius(p_raw jsonb)
RETURNS integer
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  v_type text;
  v_text text;
  v_num numeric;
BEGIN
  IF p_raw IS NULL THEN
    RAISE EXCEPTION 'invalid_verification_radius' USING ERRCODE = '22023';
  END IF;

  v_type := jsonb_typeof(p_raw);
  IF v_type = 'number' THEN
    v_text := btrim(p_raw::text);
  ELSIF v_type = 'string' THEN
    v_text := btrim(p_raw #>> '{}');
  ELSE
    RAISE EXCEPTION 'invalid_verification_radius' USING ERRCODE = '22023';
  END IF;

  IF v_text IS NULL OR v_text = '' THEN
    RAISE EXCEPTION 'invalid_verification_radius' USING ERRCODE = '22023';
  END IF;

  -- Normalize Arabic-Indic (U+0660..U+0669) and Extended Arabic-Indic (U+06F0..U+06F9) digits.
  v_text := translate(
    v_text,
    '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹',
    '01234567890123456789'
  );

  -- Require strictly positive whole digits (no sign, decimal point, exponent, or letters).
  IF v_text !~ '^[0-9]+$' THEN
    RAISE EXCEPTION 'invalid_verification_radius' USING ERRCODE = '22023';
  END IF;

  BEGIN
    v_num := v_text::numeric;
  EXCEPTION WHEN OTHERS THEN
    RAISE EXCEPTION 'invalid_verification_radius' USING ERRCODE = '22023';
  END;

  IF v_num <= 0 OR v_num > 2147483647 THEN
    RAISE EXCEPTION 'invalid_verification_radius' USING ERRCODE = '22023';
  END IF;

  RETURN v_num::integer;
END;
$$;

REVOKE ALL ON FUNCTION private.parse_verification_radius(jsonb) FROM PUBLIC, anon, authenticated;

-- Update manage_organization: validate/persist verification_radius_m,
-- preserve saved value when omitted on update, default to 50 on create,
-- audit old/new values, enforce expected_version, and atomically create a new
-- policy_versions revision when a branch with a current session changes
-- policy-relevant location fields.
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

      IF NOT FOUND OR (p_expected_version IS NOT NULL AND old_br.version <> p_expected_version) THEN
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

      PERFORM private.append_audit(
        p_company_id,
        uid,
        'branch',
        new_br.id::text,
        'update',
        NULL,
        jsonb_build_object(
          'name', old_br.name,
          'latitude', old_br.latitude,
          'longitude', old_br.longitude,
          'location_required', old_br.location_required,
          'verification_radius_m', old_br.verification_radius_m,
          'version', old_br.version
        ),
        jsonb_build_object(
          'name', new_br.name,
          'latitude', new_br.latitude,
          'longitude', new_br.longitude,
          'location_required', new_br.location_required,
          'verification_radius_m', new_br.verification_radius_m,
          'version', new_br.version
        )
      );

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

    PERFORM private.append_audit(
      p_company_id,
      uid,
      'branch',
      new_br.id::text,
      'create',
      NULL,
      NULL,
      jsonb_build_object(
        'name', new_br.name,
        'latitude', new_br.latitude,
        'longitude', new_br.longitude,
        'location_required', new_br.location_required,
        'verification_radius_m', new_br.verification_radius_m,
        'version', new_br.version
      )
    );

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

-- Update control_session: always snapshot the branch's verification_radius_m
-- on start/renewal, policy update, and resume (if policy lagged behind branch).
CREATE OR REPLACE FUNCTION public.control_session(
  p_company_id uuid,
  p_branch_id uuid,
  p_action text,
  p_until timestamptz DEFAULT NULL,
  p_requires_qr boolean DEFAULT false,
  p_requires_location boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  sid uuid;
  br public.branches%ROWTYPE;
  cur_pol public.policy_versions%ROWTYPE;
  until_at timestamptz := coalesce(p_until, 'infinity'::timestamptz);
  next_revision integer;
  v_req_loc boolean;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO br
  FROM public.branches
  WHERE company_id = p_company_id AND id = p_branch_id
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'branch_not_found' USING ERRCODE = 'P0002';
  END IF;

  IF p_action = 'start' THEN
    v_req_loc := p_requires_location OR br.location_required;
    IF v_req_loc AND (br.latitude IS NULL OR br.longitude IS NULL) THEN
      RAISE EXCEPTION 'location_required_without_coordinates' USING ERRCODE = '22023';
    END IF;
    UPDATE public.sessions SET state = 'expired', updated_at = now()
    WHERE company_id = p_company_id AND branch_id = p_branch_id AND state = 'active';
    INSERT INTO public.sessions (company_id, branch_id, validity, state)
    VALUES (p_company_id, p_branch_id, tstzrange(now(), until_at, '[)'), 'active')
    RETURNING id INTO sid;
    INSERT INTO public.policy_versions (
      company_id, branch_id, session_id, revision,
      requires_qr, requires_location, lat, lng, verification_radius_m
    ) VALUES (
      p_company_id, p_branch_id, sid, 1,
      p_requires_qr, v_req_loc, br.latitude, br.longitude, br.verification_radius_m
    );
    PERFORM private.resolve_alert(p_company_id, 'session_end:' || p_branch_id::text);
    RETURN jsonb_build_object(
      'session_id', sid,
      'state', 'active',
      'verification_radius_m', br.verification_radius_m
    );

  ELSIF p_action = 'stop' THEN
    UPDATE public.sessions
    SET state = 'stopped', stopped_at = now(), version = version + 1, updated_at = now()
    WHERE company_id = p_company_id AND branch_id = p_branch_id AND state = 'active'
    RETURNING id INTO sid;
    RETURN jsonb_build_object('session_id', sid, 'state', 'stopped');

  ELSIF p_action = 'resume' THEN
    UPDATE public.sessions
    SET state = 'active', stopped_at = NULL, version = version + 1, updated_at = now()
    WHERE company_id = p_company_id AND branch_id = p_branch_id AND state = 'stopped'
    RETURNING id INTO sid;

    IF sid IS NOT NULL THEN
      cur_pol := private.latest_policy(p_company_id, sid);
      IF cur_pol.id IS NOT NULL AND (
        cur_pol.verification_radius_m IS DISTINCT FROM br.verification_radius_m
        OR cur_pol.lat IS DISTINCT FROM br.latitude
        OR cur_pol.lng IS DISTINCT FROM br.longitude
      ) THEN
        v_req_loc := cur_pol.requires_location OR br.location_required;
        IF v_req_loc AND (br.latitude IS NULL OR br.longitude IS NULL) THEN
          RAISE EXCEPTION 'location_required_without_coordinates' USING ERRCODE = '22023';
        END IF;
        SELECT coalesce(max(revision), 0) + 1 INTO next_revision
        FROM public.policy_versions
        WHERE company_id = p_company_id AND session_id = sid;
        INSERT INTO public.policy_versions (
          company_id, branch_id, session_id, revision,
          requires_qr, requires_location, lat, lng, verification_radius_m
        ) VALUES (
          p_company_id, p_branch_id, sid, next_revision,
          cur_pol.requires_qr, v_req_loc, br.latitude, br.longitude, br.verification_radius_m
        );
      END IF;
    END IF;

    RETURN jsonb_build_object(
      'session_id', sid,
      'state', 'active',
      'verification_radius_m', br.verification_radius_m
    );

  ELSIF p_action = 'policy' THEN
    SELECT id INTO sid
    FROM public.sessions
    WHERE company_id = p_company_id
      AND branch_id = p_branch_id
      AND state IN ('active', 'stopped')
    ORDER BY created_at DESC
    LIMIT 1
    FOR UPDATE;
    IF sid IS NULL THEN
      RAISE EXCEPTION 'invalid_action';
    END IF;
    v_req_loc := p_requires_location OR br.location_required;
    IF v_req_loc AND (br.latitude IS NULL OR br.longitude IS NULL) THEN
      RAISE EXCEPTION 'location_required_without_coordinates' USING ERRCODE = '22023';
    END IF;
    SELECT coalesce(max(revision), 0) + 1 INTO next_revision
    FROM public.policy_versions
    WHERE company_id = p_company_id AND session_id = sid;
    INSERT INTO public.policy_versions (
      company_id, branch_id, session_id, revision,
      requires_qr, requires_location, lat, lng, verification_radius_m
    ) VALUES (
      p_company_id,
      p_branch_id,
      sid,
      next_revision,
      p_requires_qr,
      v_req_loc,
      br.latitude,
      br.longitude,
      br.verification_radius_m
    );
    RETURN jsonb_build_object(
      'session_id', sid,
      'state', 'policy',
      'revision', next_revision,
      'verification_radius_m', br.verification_radius_m
    );
  END IF;

  RAISE EXCEPTION 'invalid_action';
END;
$$;

REVOKE ALL ON FUNCTION public.control_session(uuid, uuid, text, timestamptz, boolean, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.control_session(uuid, uuid, text, timestamptz, boolean, boolean) TO authenticated;

-- Update employee_prepare_punch: return effective verification_radius_m / allowed_radius_m
-- without exposing branch coordinates, and fail safely if location is required without valid config.
CREATE OR REPLACE FUNCTION public.employee_prepare_punch(
  p_request_id uuid,
  p_employee_code text,
  p_pin text,
  p_action text,
  p_branch_token text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  code text := btrim(coalesce(p_employee_code, ''));
  retry integer;
  emp public.employees%ROWTYPE;
  secret public.employee_secrets%ROWTYPE;
  asg public.assignments%ROWTYPE;
  sh public.shift_instances%ROWTYPE;
  sess public.sessions%ROWTYPE;
  pol public.policy_versions%ROWTYPE;
  br public.branches%ROWTYPE;
  existing public.punch_attempts%ROWTYPE;
  punch public.punches%ROWTYPE;
  pending private.punch_challenges%ROWTYPE;
  digest text;
  challenge text;
  last_ok timestamptz;
  open_i public.intervals%ROWTYPE;
  in_service boolean;
  session_live boolean;
  session_stopped boolean;
  eligible boolean;
  branch uuid;
  effective_radius integer;
BEGIN
  IF p_request_id IS NULL OR p_action NOT IN ('IN', 'OUT') OR p_pin IS NULL OR p_pin !~ '^[0-9]{6}$' THEN
    RETURN private.generic_fail(0);
  END IF;

  retry := private.rate_locked(code);
  IF retry > 0 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'rate_limited', 'retry_after_s', retry);
  END IF;

  SELECT * INTO emp FROM public.employees WHERE employee_code = code;
  IF NOT FOUND THEN
    retry := private.rate_fail(code);
    RETURN private.generic_fail(retry);
  END IF;

  SELECT * INTO secret FROM public.employee_secrets
  WHERE company_id = emp.company_id AND employee_id = emp.id;
  IF NOT FOUND OR secret.pin_hash IS DISTINCT FROM extensions.crypt(p_pin, secret.pin_hash) THEN
    retry := private.rate_fail(code);
    RETURN private.generic_fail(retry);
  END IF;

  PERFORM private.rate_clear(code);

  SELECT * INTO existing FROM public.punch_attempts WHERE request_id = p_request_id;
  IF FOUND THEN
    IF existing.employee_id IS DISTINCT FROM emp.id OR existing.action IS DISTINCT FROM p_action THEN
      RETURN jsonb_build_object('ok', false, 'error', 'request_conflict');
    END IF;
    IF existing.result = 'accepted' THEN
      SELECT * INTO punch
      FROM public.punches
      WHERE company_id = emp.company_id AND attempt_id = existing.id;
      RETURN private.build_punch_receipt(
        emp.company_id,
        p_request_id,
        punch,
        emp.employee_code,
        true
      );
    END IF;
    RETURN jsonb_build_object('ok', false, 'error', 'request_final', 'reason', existing.reason_code);
  END IF;

  BEGIN
    sh := private.ensure_shift(emp.company_id, emp.id, now());
  EXCEPTION WHEN OTHERS THEN
    sh := NULL;
  END;

  open_i := private.open_interval_for(emp.company_id, emp.id);
  IF sh.id IS NULL AND open_i.shift_id IS NOT NULL THEN
    SELECT * INTO sh
    FROM public.shift_instances
    WHERE company_id = emp.company_id AND id = open_i.shift_id;
  END IF;

  SELECT * INTO asg FROM public.assignments
  WHERE company_id = emp.company_id AND employee_id = emp.id AND active_dates @> private.cairo_date(now())
  LIMIT 1;
  in_service := FOUND AND emp.archived_at IS NULL;
  branch := coalesce(sh.branch_id, asg.branch_id);

  IF branch IS NOT NULL THEN
    SELECT * INTO br FROM public.branches WHERE company_id = emp.company_id AND id = branch;
    sess := private.current_session(emp.company_id, branch, now());
  END IF;

  session_stopped := sess.id IS NOT NULL AND sess.state = 'stopped';
  session_live := sess.id IS NOT NULL AND sess.state = 'active' AND sess.validity @> now();

  IF sess.id IS NOT NULL THEN
    pol := private.latest_policy(emp.company_id, sess.id);
  END IF;

  SELECT * INTO pending FROM private.punch_challenges
  WHERE request_id = p_request_id AND consumed_at IS NULL;
  IF FOUND THEN
    IF pending.employee_id IS DISTINCT FROM emp.id
       OR pending.company_id IS DISTINCT FROM emp.company_id
       OR pending.branch_id IS DISTINCT FROM branch
       OR pending.action IS DISTINCT FROM p_action
       OR pending.policy_id IS DISTINCT FROM pol.id
       OR pending.credential_version IS DISTINCT FROM secret.credential_version THEN
      RETURN jsonb_build_object('ok', false, 'error', 'request_conflict');
    END IF;
  END IF;

  IF session_stopped THEN
    RETURN jsonb_build_object('ok', false, 'error', 'session_stopped');
  END IF;

  IF pol.requires_qr THEN
    IF p_branch_token IS NULL THEN
      RETURN jsonb_build_object('ok', false, 'error', 'qr_required');
    END IF;
    digest := private.token_digest(p_branch_token);
    IF NOT EXISTS (
      SELECT 1 FROM public.branch_tokens t
      WHERE t.company_id = emp.company_id
        AND t.branch_id = branch
        AND t.token_digest = digest
        AND t.revoked_at IS NULL
    ) THEN
      RETURN jsonb_build_object('ok', false, 'error', 'qr_mismatch');
    END IF;
  END IF;

  last_ok := private.last_success_at(emp.company_id, emp.id);
  IF last_ok IS NOT NULL AND now() < last_ok + interval '5 minutes' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'cooldown', 'retry_after_s',
      ceil(EXTRACT(EPOCH FROM ((last_ok + interval '5 minutes') - now())))::int);
  END IF;

  eligible := private.open_interval_eligible(emp.company_id, emp.id, now());

  IF p_action = 'IN' AND (NOT in_service OR NOT session_live) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'in_not_allowed');
  END IF;

  IF p_action = 'OUT' AND (NOT in_service OR NOT session_live) THEN
    IF NOT eligible THEN
      RETURN jsonb_build_object('ok', false, 'error', 'out_not_allowed');
    END IF;
  END IF;

  IF branch IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', CASE WHEN p_action = 'IN' THEN 'in_not_allowed' ELSE 'out_not_allowed' END);
  END IF;

  effective_radius := coalesce(pol.verification_radius_m, br.verification_radius_m);

  IF coalesce(pol.requires_location, false) THEN
    IF pol.lat IS NULL OR pol.lng IS NULL OR effective_radius IS NULL OR effective_radius <= 0 THEN
      RETURN jsonb_build_object('ok', false, 'error', 'location_config_invalid');
    END IF;
  END IF;

  challenge := encode(extensions.gen_random_bytes(24), 'hex');
  INSERT INTO private.punch_challenges (
    request_id, company_id, employee_id, branch_id, action, credential_version,
    policy_id, challenge_digest, expires_at
  ) VALUES (
    p_request_id, emp.company_id, emp.id, branch, p_action,
    secret.credential_version, pol.id, private.token_digest(challenge), now() + interval '2 minutes'
  )
  ON CONFLICT (request_id) WHERE consumed_at IS NULL DO UPDATE
    SET challenge_digest = EXCLUDED.challenge_digest,
        expires_at = EXCLUDED.expires_at
    WHERE private.punch_challenges.employee_id = EXCLUDED.employee_id
      AND private.punch_challenges.company_id = EXCLUDED.company_id
      AND private.punch_challenges.branch_id IS NOT DISTINCT FROM EXCLUDED.branch_id
      AND private.punch_challenges.action = EXCLUDED.action
      AND private.punch_challenges.policy_id IS NOT DISTINCT FROM EXCLUDED.policy_id
      AND private.punch_challenges.credential_version = EXCLUDED.credential_version;

  RETURN jsonb_build_object(
    'ok', true,
    'challenge', challenge,
    'requires_qr', coalesce(pol.requires_qr, false),
    'requires_location', coalesce(pol.requires_location, false),
    'allowed_radius_m', effective_radius,
    'verification_radius_m', effective_radius,
    'action', p_action,
    'request_id', p_request_id
  );
END;
$$;

-- Update employee_record_punch: enforce server-resolved policy verification_radius_m
-- (accept dist <= effective_radius before rounding), return effective radius on
-- location_outside and policy_changed without exposing branch coordinates, and preserve
-- replay recovery of already committed punches regardless of later policy edits.
CREATE OR REPLACE FUNCTION public.employee_record_punch(
  p_request_id uuid,
  p_challenge text,
  p_branch_token text DEFAULT NULL,
  p_lat double precision DEFAULT NULL,
  p_lng double precision DEFAULT NULL,
  p_accuracy_m double precision DEFAULT NULL,
  p_measured_at timestamptz DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  ch private.punch_challenges%ROWTYPE;
  emp public.employees%ROWTYPE;
  secret public.employee_secrets%ROWTYPE;
  sh public.shift_instances%ROWTYPE;
  asg public.assignments%ROWTYPE;
  sess public.sessions%ROWTYPE;
  pol public.policy_versions%ROWTYPE;
  existing public.punch_attempts%ROWTYPE;
  punch public.punches%ROWTYPE;
  attempt_id uuid;
  last_ok timestamptz;
  dist double precision;
  age_s double precision;
  verdict text;
  reason text;
  open_i public.intervals%ROWTYPE;
  session_live boolean;
  session_stopped boolean;
  in_service boolean;
  eligible boolean;
  occurred timestamptz := now();
  branch_label text;
  effective_radius integer;
BEGIN
  IF p_request_id IS NULL OR p_challenge IS NULL THEN
    RETURN private.generic_fail(0);
  END IF;

  SELECT * INTO ch FROM private.punch_challenges
  WHERE request_id = p_request_id
  ORDER BY created_at DESC
  LIMIT 1
  FOR UPDATE;
  IF NOT FOUND OR ch.challenge_digest IS DISTINCT FROM private.token_digest(p_challenge) THEN
    RETURN private.generic_fail(0);
  END IF;

  SELECT * INTO emp FROM public.employees WHERE company_id = ch.company_id AND id = ch.employee_id FOR UPDATE;
  SELECT * INTO secret FROM public.employee_secrets WHERE company_id = ch.company_id AND employee_id = ch.employee_id;
  IF secret.credential_version IS DISTINCT FROM ch.credential_version THEN
    RETURN jsonb_build_object('ok', false, 'error', 'challenge_invalid');
  END IF;
  IF ch.expires_at <= now() AND ch.consumed_at IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'challenge_expired');
  END IF;

  -- Replay of an already committed punch always returns its original receipt even
  -- if branch policy or verification_radius_m changed afterward.
  SELECT * INTO existing FROM public.punch_attempts WHERE request_id = p_request_id;
  IF FOUND AND existing.result = 'accepted' THEN
    SELECT p.* INTO punch
    FROM public.punches p
    WHERE p.company_id = emp.company_id AND p.attempt_id = existing.id;
    RETURN private.build_punch_receipt(
      emp.company_id,
      p_request_id,
      punch,
      emp.employee_code,
      true
    );
  END IF;

  BEGIN
    sh := private.ensure_shift(emp.company_id, emp.id, occurred);
  EXCEPTION WHEN OTHERS THEN
    sh := NULL;
  END;
  open_i := private.open_interval_for(emp.company_id, emp.id);
  IF (sh.id IS NULL OR (ch.action = 'OUT' AND open_i.shift_id IS NOT NULL)) AND open_i.shift_id IS NOT NULL THEN
    SELECT * INTO sh
    FROM public.shift_instances
    WHERE company_id = emp.company_id AND id = open_i.shift_id;
  END IF;
  IF sh.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', CASE WHEN ch.action = 'IN' THEN 'in_not_allowed' ELSE 'out_not_allowed' END);
  END IF;

  SELECT * INTO asg FROM public.assignments
  WHERE company_id = emp.company_id AND id = sh.assignment_id;
  sess := private.current_session(emp.company_id, sh.branch_id, occurred);
  IF sess.id IS NOT NULL THEN
    pol := private.latest_policy(emp.company_id, sess.id);
  END IF;

  IF pol.id IS DISTINCT FROM ch.policy_id AND ch.policy_id IS NOT NULL THEN
    RETURN jsonb_build_object(
      'ok', false,
      'error', 'policy_changed',
      'requires_qr', coalesce(pol.requires_qr, false),
      'requires_location', coalesce(pol.requires_location, false),
      'allowed_radius_m', pol.verification_radius_m,
      'verification_radius_m', pol.verification_radius_m
    );
  END IF;

  IF ch.branch_id IS DISTINCT FROM sh.branch_id THEN
    RETURN jsonb_build_object('ok', false, 'error', 'request_conflict');
  END IF;

  session_stopped := sess.id IS NOT NULL AND sess.state = 'stopped';
  session_live := sess.id IS NOT NULL AND sess.state = 'active' AND sess.validity @> occurred;
  in_service := asg.active_dates @> private.cairo_date(occurred) AND emp.archived_at IS NULL;
  eligible := private.open_interval_eligible(emp.company_id, emp.id, occurred);

  last_ok := private.last_success_at(emp.company_id, emp.id);
  IF last_ok IS NOT NULL AND occurred < last_ok + interval '5 minutes' THEN
    INSERT INTO public.punch_attempts (
      company_id, request_id, employee_id, branch_id, policy_id, action, result, reason_code, received_at, credential_version
    ) VALUES (
      emp.company_id, p_request_id, emp.id, sh.branch_id, pol.id, ch.action, 'rejected', 'cooldown', occurred, secret.credential_version
    );
    UPDATE private.punch_challenges SET consumed_at = now() WHERE id = ch.id;
    RETURN jsonb_build_object('ok', false, 'error', 'cooldown');
  END IF;

  IF session_stopped
     OR (ch.action = 'IN' AND (NOT in_service OR NOT session_live))
     OR (ch.action = 'OUT' AND (NOT in_service OR NOT session_live) AND NOT eligible) THEN
    reason := CASE
      WHEN session_stopped THEN 'session_stopped'
      WHEN ch.action = 'IN' THEN 'in_not_allowed'
      ELSE 'out_not_allowed'
    END;
    INSERT INTO public.punch_attempts (
      company_id, request_id, employee_id, branch_id, policy_id, action, result, reason_code, received_at, credential_version
    ) VALUES (
      emp.company_id, p_request_id, emp.id, sh.branch_id, pol.id, ch.action, 'rejected', reason, occurred, secret.credential_version
    );
    UPDATE private.punch_challenges SET consumed_at = now() WHERE id = ch.id;
    RETURN jsonb_build_object('ok', false, 'error', reason);
  END IF;

  IF coalesce(pol.requires_qr, false) THEN
    IF p_branch_token IS NULL THEN
      RETURN jsonb_build_object('ok', false, 'error', 'qr_required');
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.branch_tokens t
      WHERE t.company_id = emp.company_id AND t.branch_id = sh.branch_id
        AND t.token_digest = private.token_digest(p_branch_token) AND t.revoked_at IS NULL
    ) THEN
      INSERT INTO public.punch_attempts (
        company_id, request_id, employee_id, branch_id, policy_id, action, result, reason_code, received_at, credential_version
      ) VALUES (
        emp.company_id, p_request_id, emp.id, sh.branch_id, pol.id, ch.action, 'rejected', 'qr_mismatch', occurred, secret.credential_version
      );
      UPDATE private.punch_challenges SET consumed_at = now() WHERE id = ch.id;
      RETURN jsonb_build_object('ok', false, 'error', 'qr_mismatch');
    END IF;
  END IF;

  effective_radius := pol.verification_radius_m;

  IF coalesce(pol.requires_location, false) THEN
    IF pol.lat IS NULL OR pol.lng IS NULL OR effective_radius IS NULL OR effective_radius <= 0 THEN
      RETURN jsonb_build_object('ok', false, 'error', 'location_config_invalid');
    END IF;
    IF p_lat IS NULL OR p_lng IS NULL OR p_accuracy_m IS NULL OR p_measured_at IS NULL THEN
      RETURN jsonb_build_object(
        'ok', false,
        'error', 'location_required',
        'allowed_radius_m', effective_radius,
        'verification_radius_m', effective_radius
      );
    END IF;
    age_s := EXTRACT(EPOCH FROM (occurred - p_measured_at));
    dist := private.haversine_m(p_lat, p_lng, pol.lat, pol.lng);
    IF age_s < 0 OR age_s > 60 THEN
      verdict := 'rejected';
      reason := 'location_stale';
    ELSIF dist > effective_radius THEN
      verdict := 'rejected';
      reason := 'location_outside';
    ELSE
      verdict := 'accepted';
      reason := NULL;
    END IF;
  END IF;

  INSERT INTO public.punch_attempts (
    company_id, request_id, employee_id, branch_id, policy_id, action, result, reason_code, received_at, credential_version
  ) VALUES (
    emp.company_id, p_request_id, emp.id, sh.branch_id, pol.id, ch.action,
    CASE WHEN verdict = 'rejected' THEN 'rejected' ELSE 'accepted' END,
    reason, occurred, secret.credential_version
  ) RETURNING id INTO attempt_id;

  IF coalesce(pol.requires_location, false) THEN
    INSERT INTO public.location_evidence (
      company_id, attempt_id, lat, lng, accuracy_m, measured_at, distance_m, verdict, reason_code
    ) VALUES (
      emp.company_id, attempt_id, p_lat, p_lng, p_accuracy_m, p_measured_at, dist, verdict, reason
    );
  END IF;

  IF verdict = 'rejected' THEN
    UPDATE private.punch_challenges SET consumed_at = now() WHERE id = ch.id;
    RETURN jsonb_build_object(
      'ok', false,
      'error', reason,
      'distance_m', dist,
      'allowed_radius_m', effective_radius,
      'verification_radius_m', effective_radius
    );
  END IF;

  SELECT b.name INTO branch_label
  FROM public.branches b
  WHERE b.company_id = emp.company_id AND b.id = sh.branch_id;

  INSERT INTO public.punches (
    company_id, employee_id, branch_id, branch_name, assignment_id, shift_id, attempt_id, action, occurred_at, source
  ) VALUES (
    emp.company_id, emp.id, sh.branch_id, branch_label, sh.assignment_id, sh.id, attempt_id, ch.action, occurred, 'self'
  ) RETURNING * INTO punch;

  PERFORM private.rebuild_shift(emp.company_id, sh.id);
  PERFORM private.bump_period(emp.company_id, sh.branch_id, sh.workday);
  UPDATE private.punch_challenges SET consumed_at = now() WHERE id = ch.id;

  RETURN private.build_punch_receipt(
    emp.company_id,
    p_request_id,
    punch,
    emp.employee_code,
    false
  );
END;
$$;

REVOKE ALL ON FUNCTION public.employee_prepare_punch(uuid, text, text, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.employee_prepare_punch(uuid, text, text, text, text) TO service_role;
REVOKE ALL ON FUNCTION public.employee_record_punch(uuid, text, text, double precision, double precision, double precision, timestamptz) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.employee_record_punch(uuid, text, text, double precision, double precision, double precision, timestamptz) TO service_role;
