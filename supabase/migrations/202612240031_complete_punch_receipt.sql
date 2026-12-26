-- Persist the branch name on each saved punch and return one consistent
-- receipt contract across initial accept, record replay, prepare replay,
-- and explicit recovery. Do not rewrite earlier applied migrations.

ALTER TABLE public.punches
  ADD COLUMN IF NOT EXISTS branch_name text;

UPDATE public.punches p
SET branch_name = b.name
FROM public.branches b
WHERE p.branch_name IS NULL
  AND b.company_id = p.company_id
  AND b.id = p.branch_id;

CREATE OR REPLACE FUNCTION private.build_punch_receipt(
  p_company_id uuid,
  p_request_id uuid,
  p_punch public.punches,
  p_employee_code text,
  p_replay boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  branch_label text;
  receipt_body jsonb;
BEGIN
  -- New punches store branch_name at insert time so later branch renames never
  -- mutate historical receipts. Legacy rows with NULL branch_name safely fall
  -- back to the referenced branch record.
  branch_label := coalesce(
    p_punch.branch_name,
    (
      SELECT b.name
      FROM public.branches b
      WHERE b.company_id = p_company_id
        AND b.id = p_punch.branch_id
    )
  );
  receipt_body := jsonb_build_object(
    'request_id', p_request_id,
    'punch_id', p_punch.id,
    'action', p_punch.action,
    'occurred_at', p_punch.occurred_at,
    'employee_code', p_employee_code,
    'branch_name', branch_label
  );
  RETURN jsonb_build_object(
    'ok', true,
    'accepted', true,
    'request_id', p_request_id,
    'punch_id', p_punch.id,
    'action', p_punch.action,
    'occurred_at', p_punch.occurred_at,
    'employee_code', p_employee_code,
    'branch_name', branch_label,
    'receipt', receipt_body
  ) || CASE WHEN p_replay THEN jsonb_build_object('replay', true) ELSE '{}'::jsonb END;
END;
$$;

REVOKE ALL ON FUNCTION private.build_punch_receipt(uuid, uuid, public.punches, text, boolean) FROM PUBLIC, anon, authenticated;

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
    'action', p_action,
    'request_id', p_request_id
  );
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
    RETURN jsonb_build_object('ok', false, 'error', 'policy_changed');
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

  IF coalesce(pol.requires_location, false) THEN
    IF p_lat IS NULL OR p_lng IS NULL OR p_accuracy_m IS NULL OR p_measured_at IS NULL THEN
      RETURN jsonb_build_object('ok', false, 'error', 'location_required');
    END IF;
    age_s := EXTRACT(EPOCH FROM (occurred - p_measured_at));
    dist := private.haversine_m(p_lat, p_lng, pol.lat, pol.lng);
    IF age_s < 0 OR age_s > 60 THEN
      verdict := 'rejected';
      reason := 'location_stale';
    ELSIF dist > 50 THEN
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
    RETURN jsonb_build_object('ok', false, 'error', reason, 'distance_m', dist);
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

CREATE OR REPLACE FUNCTION public.employee_recover_punch(
  p_request_id uuid,
  p_employee_code text,
  p_pin text,
  p_action text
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
  existing public.punch_attempts%ROWTYPE;
  punch public.punches%ROWTYPE;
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
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_found');
  END IF;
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
END;
$$;

REVOKE ALL ON FUNCTION public.employee_prepare_punch(uuid, text, text, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.employee_prepare_punch(uuid, text, text, text, text) TO service_role;
REVOKE ALL ON FUNCTION public.employee_record_punch(uuid, text, text, double precision, double precision, double precision, timestamptz) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.employee_record_punch(uuid, text, text, double precision, double precision, double precision, timestamptz) TO service_role;
REVOKE ALL ON FUNCTION public.employee_recover_punch(uuid, text, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.employee_recover_punch(uuid, text, text, text) TO service_role;
