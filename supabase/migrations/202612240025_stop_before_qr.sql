-- Manual stop outranks QR and other punch checks until the manager resumes.
-- Do not rewrite earlier applied migrations.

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
      SELECT * INTO punch FROM public.punches WHERE company_id = emp.company_id AND attempt_id = existing.id;
      RETURN jsonb_build_object(
        'ok', true, 'replay', true, 'accepted', true,
        'request_id', p_request_id, 'punch_id', punch.id,
        'action', punch.action, 'occurred_at', punch.occurred_at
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

REVOKE ALL ON FUNCTION public.employee_prepare_punch(uuid, text, text, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.employee_prepare_punch(uuid, text, text, text, text) TO service_role;
