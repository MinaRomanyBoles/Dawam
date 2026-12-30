-- Phase 2 remaining contracts: alert labels, bulk exceptions, session end,
-- GPS accuracy, cooldown retry interval, and history correction helpers.
-- Forward-only. Do not edit applied migrations 001-035.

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
      'employee_id', sh.employee_id,
      'employee_name', e.name,
      'employee_code', e.employee_code,
      'workday', sh.workday,
      'review_id', r.id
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
    WHERE a.company_id = p_company_id
      AND a.resolved_at IS NULL
      AND (p_branch_id IS NULL OR a.branch_id = p_branch_id)
  ) labeled;
  RETURN result;
END;
$$;

CREATE OR REPLACE FUNCTION public.save_exceptions_bulk(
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
    PERFORM public.save_exception(
      p_company_id,
      p_payload || jsonb_build_object('employee_id', emp)
    );
    saved := saved + 1;
  END LOOP;
  RETURN jsonb_build_object('ok', true, 'saved', saved);
END;
$$;

CREATE OR REPLACE FUNCTION public.list_employee_punches(
  p_company_id uuid,
  p_employee_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  result jsonb;
BEGIN
  PERFORM private.require_owner(p_company_id);
  SELECT coalesce(jsonb_agg(item ORDER BY item->>'occurred_at' DESC), '[]'::jsonb)
  INTO result
  FROM (
    SELECT jsonb_build_object(
      'id', p.id,
      'action', coalesce(rev.effective_action, p.action),
      'occurred_at', coalesce(rev.occurred_at, p.occurred_at),
      'workday', sh.workday,
      'shift_id', p.shift_id,
      'version', coalesce(rev.revision, p.version),
      'voided', coalesce(rev.voided, false),
      'source', p.source
    ) AS item
    FROM public.punches p
    JOIN public.shift_instances sh
      ON sh.company_id = p.company_id AND sh.id = p.shift_id
    LEFT JOIN LATERAL (
      SELECT r.effective_action, r.occurred_at, r.revision, r.voided
      FROM public.punch_revisions r
      WHERE r.company_id = p.company_id AND r.punch_id = p.id
      ORDER BY r.revision DESC
      LIMIT 1
    ) rev ON true
    WHERE p.company_id = p_company_id
      AND p.employee_id = p_employee_id
      AND coalesce(rev.voided, false) = false
  ) history;
  RETURN result;
END;
$$;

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

  IF p_action = 'start' AND p_until IS NOT NULL AND p_until <= now() THEN
    RAISE EXCEPTION 'invalid_until' USING ERRCODE = 'P0001';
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
  retry integer;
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
    retry := GREATEST(1, ceil(EXTRACT(EPOCH FROM (last_ok + interval '5 minutes' - occurred)))::integer);
    INSERT INTO public.punch_attempts (
      company_id, request_id, employee_id, branch_id, policy_id, action, result, reason_code, received_at, credential_version
    ) VALUES (
      emp.company_id, p_request_id, emp.id, sh.branch_id, pol.id, ch.action, 'rejected', 'cooldown', occurred, secret.credential_version
    );
    UPDATE private.punch_challenges SET consumed_at = now() WHERE id = ch.id;
    RETURN jsonb_build_object('ok', false, 'error', 'cooldown', 'retry_after_s', retry);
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
    ELSIF p_accuracy_m > 25 THEN
      verdict := 'rejected';
      reason := 'location_weak';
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

REVOKE ALL ON FUNCTION public.list_alert_details(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_alert_details(uuid, uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.save_exceptions_bulk(uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_exceptions_bulk(uuid, jsonb) TO authenticated;
REVOKE ALL ON FUNCTION public.list_employee_punches(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_employee_punches(uuid, uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.control_session(uuid, uuid, text, timestamptz, boolean, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.control_session(uuid, uuid, text, timestamptz, boolean, boolean) TO authenticated;
REVOKE ALL ON FUNCTION public.employee_record_punch(uuid, text, text, double precision, double precision, double precision, timestamptz) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.employee_record_punch(uuid, text, text, double precision, double precision, double precision, timestamptz) TO service_role;
