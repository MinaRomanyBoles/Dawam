-- Forward remediation for PR #1 review defects.
-- Do not rewrite earlier applied migrations.

REVOKE SELECT ON TABLE public.location_evidence FROM authenticated;
REVOKE SELECT ON TABLE public.punch_attempts FROM authenticated;
REVOKE INSERT, UPDATE ON TABLE public.branches FROM authenticated;
REVOKE INSERT, UPDATE ON TABLE public.departments FROM authenticated;
REVOKE INSERT, UPDATE ON TABLE public.employees FROM authenticated;
REVOKE INSERT, UPDATE ON TABLE public.assignments FROM authenticated;
REVOKE INSERT, UPDATE ON TABLE public.schedule_versions FROM authenticated;
REVOKE INSERT, UPDATE ON TABLE public.exceptions FROM authenticated;

CREATE TABLE IF NOT EXISTS private.manual_punch_requests (
  request_id uuid PRIMARY KEY,
  company_id uuid NOT NULL,
  review_id uuid,
  punch_id uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION public.current_qr(p_company_id uuid, p_branch_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  tok public.branch_tokens%ROWTYPE;
BEGIN
  SELECT * INTO tok
  FROM public.branch_tokens
  WHERE company_id = p_company_id AND branch_id = p_branch_id AND revoked_at IS NULL
  ORDER BY issued_at DESC
  LIMIT 1;
  RETURN jsonb_build_object(
    'issued', tok.id IS NOT NULL,
    'issued_at', tok.issued_at,
    'branch_id', p_branch_id
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.issue_qr(p_company_id uuid, p_branch_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  secret text;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.branch_tokens
    WHERE company_id = p_company_id AND branch_id = p_branch_id AND revoked_at IS NULL
  ) THEN
    RAISE EXCEPTION 'qr_already_issued' USING ERRCODE = 'P0001';
  END IF;
  secret := encode(extensions.gen_random_bytes(24), 'hex');
  INSERT INTO public.branch_tokens (company_id, branch_id, token_digest)
  VALUES (p_company_id, p_branch_id, private.token_digest(secret));
  PERFORM private.append_audit(p_company_id, uid, 'branch_token', p_branch_id::text, 'issue', NULL, NULL, '{"issued":true}'::jsonb);
  RETURN jsonb_build_object('branch_id', p_branch_id, 'token', secret);
END;
$$;

CREATE OR REPLACE FUNCTION public.rotate_qr(p_company_id uuid, p_branch_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  secret text;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  secret := encode(extensions.gen_random_bytes(24), 'hex');
  UPDATE public.branch_tokens
  SET revoked_at = now()
  WHERE company_id = p_company_id AND branch_id = p_branch_id AND revoked_at IS NULL;
  INSERT INTO public.branch_tokens (company_id, branch_id, token_digest)
  VALUES (p_company_id, p_branch_id, private.token_digest(secret));
  PERFORM private.append_audit(p_company_id, uid, 'branch_token', p_branch_id::text, 'rotate', NULL, NULL, '{"rotated":true}'::jsonb);
  RETURN jsonb_build_object('branch_id', p_branch_id, 'token', secret);
END;
$$;

CREATE OR REPLACE FUNCTION private.next_shift_start(p_company_id uuid, p_employee_id uuid, p_after timestamptz)
RETURNS timestamptz
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  d date := private.cairo_date(p_after);
  i integer;
  asg public.assignments%ROWTYPE;
  sched public.schedule_versions%ROWTYPE;
  cls record;
  start_at timestamptz;
  existing timestamptz;
BEGIN
  SELECT min(s.starts_at) INTO existing
  FROM public.shift_instances s
  WHERE s.company_id = p_company_id
    AND s.employee_id = p_employee_id
    AND s.starts_at IS NOT NULL
    AND s.starts_at > p_after;

  FOR i IN 0..14 LOOP
    SELECT * INTO asg
    FROM public.assignments
    WHERE company_id = p_company_id AND employee_id = p_employee_id AND active_dates @> (d + i)
    LIMIT 1;
    IF NOT FOUND THEN
      CONTINUE;
    END IF;
    sched := private.resolve_schedule(p_company_id, p_employee_id, asg.branch_id, d + i);
    IF sched.id IS NULL THEN
      CONTINUE;
    END IF;
    SELECT * INTO cls FROM private.classify_day(p_company_id, p_employee_id, asg.branch_id, d + i, sched.week_pattern);
    IF cls.start_local IS NULL THEN
      CONTINUE;
    END IF;
    start_at := private.cairo_ts(d + i, cls.start_local);
    IF start_at > p_after THEN
      IF existing IS NULL OR start_at < existing THEN
        RETURN start_at;
      END IF;
      RETURN existing;
    END IF;
  END LOOP;
  RETURN existing;
END;
$$;

CREATE OR REPLACE FUNCTION private.open_interval_eligible(
  p_company_id uuid,
  p_employee_id uuid,
  p_at timestamptz
)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  open_i public.intervals%ROWTYPE;
  deadline timestamptz;
  nxt timestamptz;
BEGIN
  open_i := private.open_interval_for(p_company_id, p_employee_id);
  IF open_i.id IS NULL OR open_i.started_at IS NULL THEN
    RETURN false;
  END IF;
  deadline := open_i.started_at + interval '24 hours';
  nxt := private.next_shift_start(p_company_id, p_employee_id, open_i.started_at);
  IF nxt IS NOT NULL AND nxt < deadline THEN
    deadline := nxt;
  END IF;
  RETURN p_at < deadline;
END;
$$;

CREATE OR REPLACE FUNCTION private.ensure_shift(
  p_company_id uuid,
  p_employee_id uuid,
  p_at timestamptz
)
RETURNS public.shift_instances
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  cairo_today date := private.cairo_date(p_at);
  cand date;
  asg public.assignments%ROWTYPE;
  sh public.shift_instances%ROWTYPE;
  sched public.schedule_versions%ROWTYPE;
  cls record;
  start_at timestamptz;
  end_at timestamptz;
  chosen public.shift_instances%ROWTYPE;
BEGIN
  FOREACH cand IN ARRAY ARRAY[cairo_today - 1, cairo_today] LOOP
    SELECT * INTO asg
    FROM public.assignments
    WHERE company_id = p_company_id AND employee_id = p_employee_id AND active_dates @> cand
    LIMIT 1;
    IF NOT FOUND THEN
      CONTINUE;
    END IF;

    SELECT * INTO sh
    FROM public.shift_instances
    WHERE company_id = p_company_id AND employee_id = p_employee_id AND assignment_id = asg.id AND workday = cand;

    IF NOT FOUND THEN
      sched := private.resolve_schedule(p_company_id, p_employee_id, asg.branch_id, cand);
      IF sched.id IS NULL THEN
        INSERT INTO public.shift_instances (
          company_id, assignment_id, employee_id, branch_id, workday, day_kind, flags, rule_snapshot
        ) VALUES (
          p_company_id, asg.id, p_employee_id, asg.branch_id, cand, 'missing_schedule',
          '{"missing_schedule":true}'::jsonb, '{"missing_schedule":true}'::jsonb
        )
        RETURNING * INTO sh;
        PERFORM private.open_review(p_company_id, sh.id, 'missing_schedule', 'missing_schedule:' || sh.id::text);
      ELSE
        SELECT * INTO cls FROM private.classify_day(p_company_id, p_employee_id, asg.branch_id, cand, sched.week_pattern);
        IF cls.start_local IS NOT NULL AND cls.end_local IS NOT NULL THEN
          start_at := private.cairo_ts(cand, cls.start_local);
          IF cls.end_local <= cls.start_local THEN
            end_at := private.cairo_ts(cand + 1, cls.end_local);
          ELSE
            end_at := private.cairo_ts(cand, cls.end_local);
          END IF;
        ELSE
          start_at := NULL;
          end_at := NULL;
        END IF;
        INSERT INTO public.shift_instances (
          company_id, assignment_id, employee_id, branch_id, workday, schedule_id,
          starts_at, ends_at, day_kind, flags, rule_snapshot
        ) VALUES (
          p_company_id, asg.id, p_employee_id, asg.branch_id, cand, sched.id,
          start_at, end_at, cls.day_kind, '{}'::jsonb, cls.snapshot
        )
        RETURNING * INTO sh;
      END IF;
    END IF;

    IF cand = cairo_today - 1 THEN
      IF sh.starts_at IS NOT NULL AND sh.ends_at IS NOT NULL AND sh.starts_at <= p_at AND p_at < sh.ends_at THEN
        RETURN sh;
      END IF;
      IF private.open_interval_eligible(p_company_id, p_employee_id, p_at)
         AND EXISTS (
           SELECT 1 FROM public.intervals i
           WHERE i.company_id = p_company_id AND i.shift_id = sh.id AND i.state = 'open'
         ) THEN
        RETURN sh;
      END IF;
    ELSE
      chosen := sh;
    END IF;
  END LOOP;

  IF chosen.id IS NULL THEN
    RAISE EXCEPTION 'no_assignment' USING ERRCODE = 'P0001';
  END IF;
  RETURN chosen;
END;
$$;

CREATE OR REPLACE FUNCTION private.materialize_due_day(
  p_company_id uuid,
  p_employee_id uuid,
  p_day date
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  asg public.assignments%ROWTYPE;
  sh public.shift_instances%ROWTYPE;
BEGIN
  SELECT * INTO asg
  FROM public.assignments
  WHERE company_id = p_company_id AND employee_id = p_employee_id AND active_dates @> p_day
  LIMIT 1;
  IF NOT FOUND THEN
    RETURN;
  END IF;
  sh := private.ensure_shift(p_company_id, p_employee_id, private.cairo_ts(p_day, time '12:00'));
  IF sh.ends_at IS NOT NULL AND sh.ends_at <= now() THEN
    PERFORM private.rebuild_shift(p_company_id, sh.id);
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION private.recover_due_work(p_company_id uuid DEFAULT NULL)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  sh public.shift_instances%ROWTYPE;
  sess public.sessions%ROWTYPE;
  asg public.assignments%ROWTYPE;
  today date := private.cairo_date(now());
BEGIN
  PERFORM private.apply_due_transfers(p_company_id);

  UPDATE public.sessions
  SET state = 'expired', updated_at = now()
  WHERE state = 'active'
    AND upper(validity) IS NOT NULL
    AND upper(validity) <= now()
    AND (p_company_id IS NULL OR company_id = p_company_id);

  FOR sess IN
    SELECT * FROM public.sessions
    WHERE state = 'active'
      AND upper(validity) IS NOT NULL
      AND upper(validity) > now()
      AND upper(validity) <= now() + interval '15 minutes'
      AND (p_company_id IS NULL OR company_id = p_company_id)
  LOOP
    PERFORM private.raise_alert(sess.company_id, sess.branch_id, 'session_ending', 'session_end:' || sess.branch_id::text);
  END LOOP;

  FOR asg IN
    SELECT * FROM public.assignments
    WHERE (p_company_id IS NULL OR company_id = p_company_id)
      AND (active_dates @> today OR active_dates @> (today - 1))
  LOOP
    PERFORM private.materialize_due_day(asg.company_id, asg.employee_id, today - 1);
    PERFORM private.materialize_due_day(asg.company_id, asg.employee_id, today);
  END LOOP;

  FOR sh IN
    SELECT * FROM public.shift_instances
    WHERE ends_at IS NOT NULL AND ends_at <= now()
      AND (p_company_id IS NULL OR company_id = p_company_id)
  LOOP
    IF EXISTS (
      SELECT 1 FROM public.intervals i
      WHERE i.company_id = sh.company_id AND i.shift_id = sh.id AND i.state = 'open'
    ) THEN
      PERFORM private.raise_alert(sh.company_id, sh.branch_id, 'missing_out', 'shift_end:' || sh.id::text);
    END IF;
    PERFORM private.rebuild_shift(sh.company_id, sh.id);
  END LOOP;
END;
$$;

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

  open_i := private.open_interval_for(emp.company_id, emp.id);
  eligible := private.open_interval_eligible(emp.company_id, emp.id, now());

  IF session_stopped THEN
    RETURN jsonb_build_object('ok', false, 'error', 'session_stopped');
  END IF;

  IF p_action = 'IN' AND (NOT in_service OR NOT session_live) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'in_not_allowed');
  END IF;

  IF p_action = 'OUT' AND (NOT in_service OR NOT session_live) THEN
    IF NOT eligible THEN
      RETURN jsonb_build_object('ok', false, 'error', 'out_not_allowed');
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
    'action', p_action,
    'request_id', p_request_id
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
    SELECT * INTO punch FROM public.punches WHERE company_id = emp.company_id AND attempt_id = existing.id;
    RETURN jsonb_build_object(
      'ok', true, 'replay', true, 'accepted', true,
      'request_id', p_request_id, 'punch_id', punch.id,
      'action', punch.action, 'occurred_at', punch.occurred_at,
      'employee_code', emp.employee_code
    );
  END IF;
  RETURN jsonb_build_object('ok', false, 'error', 'request_final', 'reason', existing.reason_code);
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
  punch_id uuid;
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
    SELECT * INTO punch FROM public.punches WHERE company_id = emp.company_id AND attempt_id = existing.id;
    RETURN jsonb_build_object(
      'ok', true, 'accepted', true, 'replay', true,
      'request_id', p_request_id, 'punch_id', punch.id,
      'action', punch.action, 'occurred_at', punch.occurred_at
    );
  END IF;

  sh := private.ensure_shift(emp.company_id, emp.id, occurred);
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
  open_i := private.open_interval_for(emp.company_id, emp.id);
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

  INSERT INTO public.punches (
    company_id, employee_id, branch_id, assignment_id, shift_id, attempt_id, action, occurred_at, source
  ) VALUES (
    emp.company_id, emp.id, sh.branch_id, sh.assignment_id, sh.id, attempt_id, ch.action, occurred, 'self'
  ) RETURNING id INTO punch_id;

  PERFORM private.rebuild_shift(emp.company_id, sh.id);
  PERFORM private.bump_period(emp.company_id, sh.branch_id, sh.workday);
  UPDATE private.punch_challenges SET consumed_at = now() WHERE id = ch.id;

  RETURN jsonb_build_object(
    'ok', true, 'accepted', true,
    'request_id', p_request_id, 'punch_id', punch_id,
    'action', ch.action, 'occurred_at', occurred
  );
END;
$$;

CREATE OR REPLACE FUNCTION private.lock_branch_month(
  p_company_id uuid,
  p_branch_id uuid,
  p_day date,
  p_expected_version bigint DEFAULT NULL
)
RETURNS public.branch_periods
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  per public.branch_periods%ROWTYPE;
BEGIN
  PERFORM private.ensure_period(p_company_id, p_branch_id, p_day);
  SELECT * INTO per
  FROM public.branch_periods
  WHERE company_id = p_company_id
    AND branch_id = p_branch_id
    AND month_start = date_trunc('month', p_day)::date
  FOR UPDATE;
  IF per.state = 'closed' THEN
    RAISE EXCEPTION 'period_closed' USING ERRCODE = 'P0001';
  END IF;
  IF p_expected_version IS NOT NULL AND per.source_version IS DISTINCT FROM p_expected_version THEN
    RAISE EXCEPTION 'version_conflict' USING ERRCODE = 'P0001';
  END IF;
  RETURN per;
END;
$$;

CREATE OR REPLACE FUNCTION public.save_schedule(
  p_company_id uuid,
  p_payload jsonb,
  p_expected_version integer DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  new_id uuid;
  start_on date := (p_payload->>'start_on')::date;
  end_on date := (p_payload->>'end_on')::date;
  branch uuid := (p_payload->>'branch_id')::uuid;
  emp uuid := (p_payload->>'employee_id')::uuid;
  rec record;
  d date;
BEGIN
  IF branch IS NULL AND emp IS NOT NULL THEN
    SELECT branch_id INTO branch FROM public.assignments
    WHERE company_id = p_company_id AND employee_id = emp AND active_dates @> start_on
    LIMIT 1;
  END IF;
  IF branch IS NULL THEN
    FOR rec IN SELECT id FROM public.branches WHERE company_id = p_company_id AND archived_at IS NULL LOOP
      d := start_on;
      WHILE d < coalesce(end_on, start_on + 1) LOOP
        PERFORM private.lock_branch_month(p_company_id, rec.id, d, NULL);
        d := (date_trunc('month', d) + interval '1 month')::date;
      END LOOP;
    END LOOP;
  ELSE
    d := start_on;
    WHILE d < coalesce(end_on, start_on + 1) LOOP
      PERFORM private.lock_branch_month(p_company_id, branch, d, p_expected_version);
      d := (date_trunc('month', d) + interval '1 month')::date;
    END LOOP;
  END IF;

  INSERT INTO public.schedule_versions (
    company_id, branch_id, employee_id, active_dates, week_pattern, timezone
  ) VALUES (
    p_company_id, (p_payload->>'branch_id')::uuid, emp,
    daterange(start_on, end_on, '[)'), p_payload->'week_pattern', 'Africa/Cairo'
  ) RETURNING id INTO new_id;

  IF branch IS NOT NULL THEN
    d := start_on;
    WHILE d < coalesce(end_on, start_on + 1) LOOP
      PERFORM private.bump_period(p_company_id, branch, d);
      d := (date_trunc('month', d) + interval '1 month')::date;
    END LOOP;
  END IF;
  PERFORM private.append_audit(p_company_id, uid, 'schedule', new_id::text, 'save', NULL, NULL, p_payload);
  RETURN jsonb_build_object('id', new_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.save_exception(
  p_company_id uuid,
  p_payload jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  new_id uuid;
  conflict boolean;
  workday date := (p_payload->>'workday')::date;
  branch uuid := (p_payload->>'branch_id')::uuid;
  emp uuid := (p_payload->>'employee_id')::uuid;
  rec record;
BEGIN
  IF p_payload->>'kind' = 'mission' THEN
    SELECT EXISTS (
      SELECT 1 FROM public.exceptions e
      WHERE e.company_id = p_company_id
        AND e.workday = workday
        AND e.kind IN ('holiday', 'rest')
        AND e.employee_id IS NOT DISTINCT FROM emp
        AND e.branch_id IS NOT DISTINCT FROM branch
    ) INTO conflict;
    IF conflict AND coalesce((p_payload->>'resolve_conflict')::boolean, false) IS NOT TRUE THEN
      RAISE EXCEPTION 'mission_conflict' USING ERRCODE = 'P0001';
    END IF;
  END IF;
  IF branch IS NULL AND emp IS NOT NULL THEN
    SELECT branch_id INTO branch FROM public.assignments
    WHERE company_id = p_company_id AND employee_id = emp AND active_dates @> workday
    LIMIT 1;
  END IF;
  IF branch IS NULL THEN
    FOR rec IN SELECT id FROM public.branches WHERE company_id = p_company_id AND archived_at IS NULL LOOP
      PERFORM private.lock_branch_month(p_company_id, rec.id, workday, NULL);
    END LOOP;
  ELSE
    PERFORM private.lock_branch_month(p_company_id, branch, workday, NULL);
  END IF;
  INSERT INTO public.exceptions (
    company_id, branch_id, employee_id, workday, kind, shift_override, reason
  ) VALUES (
    p_company_id, (p_payload->>'branch_id')::uuid, emp, workday,
    p_payload->>'kind', p_payload->'shift_override', p_payload->>'reason'
  ) RETURNING id INTO new_id;
  IF branch IS NOT NULL THEN
    PERFORM private.bump_period(p_company_id, branch, workday);
  END IF;
  PERFORM private.append_audit(p_company_id, uid, 'exception', new_id::text, 'save', p_payload->>'reason', NULL, p_payload);
  RETURN jsonb_build_object('id', new_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.resolve_review(
  p_company_id uuid,
  p_review_id uuid,
  p_decision jsonb,
  p_reason text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  rv public.reviews%ROWTYPE;
  sh public.shift_instances%ROWTYPE;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO rv FROM public.reviews
  WHERE company_id = p_company_id AND id = p_review_id AND status = 'open'
  FOR UPDATE;
  IF rv.id IS NULL THEN
    RAISE EXCEPTION 'not_found';
  END IF;
  SELECT * INTO sh FROM public.shift_instances WHERE company_id = p_company_id AND id = rv.shift_id;
  PERFORM private.lock_branch_month(p_company_id, sh.branch_id, sh.workday, NULL);
  UPDATE public.reviews
  SET status = 'decided', decision = p_decision, decided_by = uid, decided_at = now(), reason = p_reason
  WHERE company_id = p_company_id AND id = p_review_id AND status = 'open'
  RETURNING * INTO rv;
  PERFORM private.rebuild_shift(p_company_id, rv.shift_id);
  PERFORM private.bump_period(p_company_id, sh.branch_id, sh.workday);
  PERFORM private.append_audit(p_company_id, uid, 'review', p_review_id::text, 'resolve', p_reason, NULL, p_decision);
  RETURN jsonb_build_object('id', rv.id, 'status', 'decided');
END;
$$;

CREATE OR REPLACE FUNCTION public.check_close(p_company_id uuid, p_branch_id uuid, p_month_start date)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  blockers jsonb := '[]'::jsonb;
  rec record;
  asg public.assignments%ROWTYPE;
  sched public.schedule_versions%ROWTYPE;
  cls record;
  d date;
  month_end date := (p_month_start + interval '1 month')::date;
  start_at timestamptz;
  end_at timestamptz;
  per public.branch_periods%ROWTYPE;
BEGIN
  PERFORM private.ensure_period(p_company_id, p_branch_id, p_month_start);
  SELECT * INTO per FROM public.branch_periods
  WHERE company_id = p_company_id AND branch_id = p_branch_id AND month_start = p_month_start;

  FOR asg IN
    SELECT * FROM public.assignments
    WHERE company_id = p_company_id AND branch_id = p_branch_id
      AND active_dates && daterange(p_month_start, month_end, '[)')
  LOOP
    d := greatest(p_month_start, lower(asg.active_dates));
    WHILE d < month_end AND (upper(asg.active_dates) IS NULL OR d < upper(asg.active_dates)) LOOP
      sched := private.resolve_schedule(p_company_id, asg.employee_id, p_branch_id, d);
      IF sched.id IS NOT NULL THEN
        SELECT * INTO cls FROM private.classify_day(p_company_id, asg.employee_id, p_branch_id, d, sched.week_pattern);
        IF cls.start_local IS NOT NULL AND cls.end_local IS NOT NULL THEN
          start_at := private.cairo_ts(d, cls.start_local);
          IF cls.end_local <= cls.start_local THEN
            end_at := private.cairo_ts(d + 1, cls.end_local);
          ELSE
            end_at := private.cairo_ts(d, cls.end_local);
          END IF;
          IF end_at > now() THEN
            blockers := blockers || jsonb_build_object('workday', d, 'reason', 'shift_not_ended');
          END IF;
        END IF;
      END IF;
      d := d + 1;
    END LOOP;
  END LOOP;

  FOR rec IN
    SELECT s.id, s.workday, s.ends_at
    FROM public.shift_instances s
    WHERE s.company_id = p_company_id AND s.branch_id = p_branch_id
      AND date_trunc('month', s.workday)::date = p_month_start
  LOOP
    IF rec.ends_at IS NOT NULL AND rec.ends_at > now() THEN
      blockers := blockers || jsonb_build_object('shift_id', rec.id, 'reason', 'shift_not_ended');
    END IF;
  END LOOP;
  FOR rec IN
    SELECT i.id, i.shift_id, i.state
    FROM public.intervals i
    JOIN public.shift_instances s ON s.company_id = i.company_id AND s.id = i.shift_id
    WHERE i.company_id = p_company_id AND s.branch_id = p_branch_id
      AND date_trunc('month', s.workday)::date = p_month_start
      AND i.state IN ('open', 'missing_in', 'missing_out')
  LOOP
    blockers := blockers || jsonb_build_object('interval_id', rec.id, 'reason', rec.state);
  END LOOP;
  FOR rec IN
    SELECT r.id
    FROM public.reviews r
    JOIN public.shift_instances s ON s.company_id = r.company_id AND s.id = r.shift_id
    WHERE r.company_id = p_company_id AND s.branch_id = p_branch_id
      AND date_trunc('month', s.workday)::date = p_month_start
      AND r.status = 'open'
  LOOP
    blockers := blockers || jsonb_build_object('review_id', rec.id, 'reason', 'pending_review');
  END LOOP;
  RETURN jsonb_build_object(
    'ok', blockers = '[]'::jsonb,
    'blockers', blockers,
    'source_version', per.source_version,
    'month_start', p_month_start
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.close_month(
  p_company_id uuid,
  p_branch_id uuid,
  p_month_start date,
  p_expected_version bigint
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  chk jsonb;
  per public.branch_periods%ROWTYPE;
  rev integer;
  snap jsonb;
  cid uuid;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO per FROM public.branch_periods
  WHERE company_id = p_company_id AND branch_id = p_branch_id AND month_start = p_month_start
  FOR UPDATE;
  IF per.source_version IS DISTINCT FROM p_expected_version THEN
    RAISE EXCEPTION 'version_conflict';
  END IF;
  chk := public.check_close(p_company_id, p_branch_id, p_month_start);
  IF (chk->>'ok')::boolean IS NOT TRUE THEN
    RETURN chk;
  END IF;
  SELECT coalesce(max(revision), 0) + 1 INTO rev
  FROM public.closures WHERE company_id = p_company_id AND period_id = per.id;
  SELECT jsonb_build_object(
    'days', coalesce(jsonb_agg(to_jsonb(od)), '[]'::jsonb),
    'employees', count(DISTINCT od.employee_id),
    'punches', (
      SELECT count(*) FROM public.punches p
      WHERE p.company_id = p_company_id AND p.branch_id = p_branch_id
        AND date_trunc('month', private.cairo_date(p.occurred_at))::date = p_month_start
    )
  ) INTO snap
  FROM public.operational_days od
  WHERE od.company_id = p_company_id AND od.branch_id = p_branch_id
    AND date_trunc('month', od.workday)::date = p_month_start;
  INSERT INTO public.closures (company_id, period_id, revision, source_version, closed_by, snapshot)
  VALUES (p_company_id, per.id, rev, per.source_version, uid, snap)
  RETURNING id INTO cid;
  UPDATE public.branch_periods SET state = 'closed' WHERE company_id = p_company_id AND id = per.id;
  PERFORM private.append_audit(p_company_id, uid, 'period', per.id::text, 'close', NULL, NULL, jsonb_build_object('revision', rev));
  RETURN jsonb_build_object('ok', true, 'closure_id', cid, 'revision', rev, 'source_version', per.source_version);
END;
$$;

CREATE OR REPLACE FUNCTION public.reopen_month(
  p_company_id uuid,
  p_closure_id uuid,
  p_reason text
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

CREATE OR REPLACE FUNCTION public.read_dashboard(p_company_id uuid, p_branch_id uuid DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  open_alerts integer;
  present integer;
  absent integer;
  incomplete integer;
  reviews integer;
  today date := private.cairo_date(now());
  company_name text;
  scope_label text;
  recent jsonb;
BEGIN
  PERFORM private.recover_due_work(p_company_id);
  SELECT name INTO company_name FROM public.companies WHERE id = p_company_id;
  IF p_branch_id IS NULL THEN
    scope_label := company_name;
  ELSE
    SELECT name INTO scope_label FROM public.branches WHERE company_id = p_company_id AND id = p_branch_id;
  END IF;
  SELECT count(*) INTO open_alerts
  FROM public.alerts
  WHERE company_id = p_company_id AND resolved_at IS NULL
    AND (p_branch_id IS NULL OR branch_id = p_branch_id);
  SELECT count(*) INTO present
  FROM public.intervals i
  JOIN public.shift_instances s ON s.company_id = i.company_id AND s.id = i.shift_id
  WHERE i.company_id = p_company_id AND i.state = 'open'
    AND (p_branch_id IS NULL OR s.branch_id = p_branch_id);
  SELECT count(*) INTO absent
  FROM public.operational_days
  WHERE company_id = p_company_id AND workday = today AND status = 'absent'
    AND (p_branch_id IS NULL OR branch_id = p_branch_id);
  SELECT count(*) INTO incomplete
  FROM public.intervals i
  JOIN public.shift_instances s ON s.company_id = i.company_id AND s.id = i.shift_id
  WHERE i.company_id = p_company_id AND i.state IN ('missing_in', 'missing_out')
    AND (p_branch_id IS NULL OR s.branch_id = p_branch_id);
  SELECT count(*) INTO reviews
  FROM public.reviews r
  JOIN public.shift_instances s ON s.company_id = r.company_id AND s.id = r.shift_id
  WHERE r.company_id = p_company_id AND r.status = 'open'
    AND (p_branch_id IS NULL OR s.branch_id = p_branch_id);
  SELECT coalesce(jsonb_agg(item), '[]'::jsonb) INTO recent
  FROM (
    SELECT jsonb_build_object(
      'employee_name', e.name,
      'action', p.action,
      'occurred_at', p.occurred_at
    ) AS item
    FROM public.punches p
    JOIN public.employees e ON e.company_id = p.company_id AND e.id = p.employee_id
    WHERE p.company_id = p_company_id
      AND (p_branch_id IS NULL OR p.branch_id = p_branch_id)
    ORDER BY p.occurred_at DESC, p.id DESC
    LIMIT 8
  ) q;
  RETURN jsonb_build_object(
    'company_id', p_company_id,
    'company_name', company_name,
    'scope_label', scope_label,
    'open_alerts', open_alerts,
    'present', present,
    'absent', absent,
    'incomplete', incomplete,
    'review_count', reviews,
    'recent', recent,
    'generated_at', now(),
    'workday', today
  );
END;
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
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (SELECT 1 FROM public.report_runs WHERE company_id = p_company_id AND request_id = p_request_id AND status = 'success') THEN
    RETURN public.read_last_report(p_company_id, kind, coalesce(p_filters, '{}'::jsonb) - 'kind');
  END IF;

  SELECT coalesce(jsonb_object_agg(bp.branch_id::text || ':' || bp.month_start::text, bp.source_version), '{}'::jsonb)
    INTO versions
  FROM public.branch_periods bp
  WHERE bp.company_id = p_company_id;

  BEGIN
    INSERT INTO public.report_runs (
      company_id, report_type, filters, filter_key, source_versions, initiated_by, request_id, status
    ) VALUES (
      p_company_id, kind, coalesce(p_filters, '{}'::jsonb) - 'kind', fk, versions, uid, p_request_id, 'success'
    ) RETURNING id INTO run_id;

    IF kind = 'punches' THEN
      FOR rec IN
        SELECT p.id, e.employee_code, e.name, p.action, p.occurred_at, p.source
        FROM public.punches p
        JOIN public.employees e ON e.company_id = p.company_id AND e.id = p.employee_id
        LEFT JOIN public.assignments a ON a.company_id = p.company_id AND a.id = p.assignment_id
        WHERE p.company_id = p_company_id
          AND (p_filters->>'branch_id' IS NULL OR p.branch_id = (p_filters->>'branch_id')::uuid)
          AND (p_filters->>'employee_id' IS NULL OR p.employee_id = (p_filters->>'employee_id')::uuid)
          AND (p_filters->>'department_id' IS NULL OR a.department_id = (p_filters->>'department_id')::uuid)
          AND (p_filters->>'from' IS NULL OR private.cairo_date(p.occurred_at) >= (p_filters->>'from')::date)
          AND (p_filters->>'to' IS NULL OR private.cairo_date(p.occurred_at) <= (p_filters->>'to')::date)
        ORDER BY p.occurred_at, p.id
      LOOP
        n := n + 1;
        INSERT INTO public.report_rows (company_id, run_id, row_no, row_kind, payload)
        VALUES (p_company_id, run_id, n, 'punch', jsonb_build_object(
          'punch_id', rec.id, 'employee_code', rec.employee_code, 'name', rec.name,
          'action', rec.action, 'occurred_at', rec.occurred_at, 'source', rec.source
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

CREATE OR REPLACE FUNCTION public.read_report_rows(
  p_company_id uuid,
  p_run_id uuid,
  p_offset integer DEFAULT 0,
  p_limit integer DEFAULT 500
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
BEGIN
  RETURN coalesce((
    SELECT jsonb_agg(jsonb_build_object('row_no', r.row_no, 'payload', r.payload) ORDER BY r.row_no)
    FROM (
      SELECT row_no, payload
      FROM public.report_rows
      WHERE company_id = p_company_id AND run_id = p_run_id
      ORDER BY row_no
      OFFSET greatest(p_offset, 0)
      LIMIT least(greatest(p_limit, 1), 500)
    ) r
  ), '[]'::jsonb);
END;
$$;

DROP FUNCTION IF EXISTS public.manual_punch(uuid, uuid, text, timestamptz, text, uuid);

CREATE OR REPLACE FUNCTION public.manual_punch(
  p_company_id uuid,
  p_employee_id uuid,
  p_action text,
  p_occurred_at timestamptz,
  p_reason text,
  p_shift_id uuid DEFAULT NULL,
  p_review_id uuid DEFAULT NULL,
  p_request_id uuid DEFAULT NULL,
  p_expected_version integer DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  sh public.shift_instances%ROWTYPE;
  pid uuid;
  existing private.manual_punch_requests%ROWTYPE;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  IF p_request_id IS NOT NULL THEN
    SELECT * INTO existing FROM private.manual_punch_requests WHERE request_id = p_request_id;
    IF FOUND THEN
      RETURN jsonb_build_object('punch_id', existing.punch_id, 'replay', true);
    END IF;
  END IF;
  IF p_shift_id IS NOT NULL THEN
    SELECT * INTO sh
    FROM public.shift_instances
    WHERE company_id = p_company_id AND id = p_shift_id AND employee_id = p_employee_id
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'shift_not_found' USING ERRCODE = 'P0001';
    END IF;
  ELSE
    sh := private.ensure_shift(p_company_id, p_employee_id, p_occurred_at);
  END IF;
  IF p_review_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.reviews
    WHERE company_id = p_company_id AND id = p_review_id AND shift_id = sh.id AND status = 'open'
  ) THEN
    RAISE EXCEPTION 'version_conflict' USING ERRCODE = 'P0001';
  END IF;
  PERFORM private.assert_shift_correction(sh, p_occurred_at);
  PERFORM private.lock_branch_month(p_company_id, sh.branch_id, sh.workday, NULL);
  PERFORM private.bump_period(p_company_id, sh.branch_id, sh.workday);
  INSERT INTO public.punches (
    company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
  ) VALUES (
    p_company_id, p_employee_id, sh.branch_id, sh.assignment_id, sh.id, p_action, p_occurred_at, 'manual', uid, p_reason
  ) RETURNING id INTO pid;
  IF p_request_id IS NOT NULL THEN
    INSERT INTO private.manual_punch_requests (request_id, company_id, review_id, punch_id)
    VALUES (p_request_id, p_company_id, p_review_id, pid);
  END IF;
  PERFORM private.rebuild_shift(p_company_id, sh.id);
  PERFORM private.append_audit(p_company_id, uid, 'punch', pid::text, 'manual', p_reason, NULL,
    jsonb_build_object('action', p_action, 'occurred_at', p_occurred_at, 'shift_id', sh.id));
  RETURN jsonb_build_object('punch_id', pid, 'shift_id', sh.id, 'workday', sh.workday);
END;
$$;

REVOKE ALL ON FUNCTION public.current_qr(uuid, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.issue_qr(uuid, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.read_report_rows(uuid, uuid, integer, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.current_qr(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.issue_qr(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.rotate_qr(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.read_report_rows(uuid, uuid, integer, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_schedule(uuid, jsonb, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_exception(uuid, jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_review(uuid, uuid, jsonb, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.check_close(uuid, uuid, date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.close_month(uuid, uuid, date, bigint) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reopen_month(uuid, uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.read_dashboard(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.refresh_report(uuid, text, jsonb, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.manual_punch(uuid, uuid, text, timestamptz, text, uuid, uuid, uuid, integer) TO authenticated;
REVOKE ALL ON FUNCTION public.employee_prepare_punch(uuid, text, text, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.employee_record_punch(uuid, text, text, double precision, double precision, double precision, timestamptz) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.employee_recover_punch(uuid, text, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.employee_prepare_punch(uuid, text, text, text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.employee_record_punch(uuid, text, text, double precision, double precision, double precision, timestamptz) TO service_role;
GRANT EXECUTE ON FUNCTION public.employee_recover_punch(uuid, text, text, text) TO service_role;
GRANT EXECUTE ON FUNCTION private.next_shift_start(uuid, uuid, timestamptz) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.open_interval_eligible(uuid, uuid, timestamptz) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.materialize_due_day(uuid, uuid, date) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.lock_branch_month(uuid, uuid, date, bigint) TO postgres, service_role;
GRANT ALL ON TABLE private.manual_punch_requests TO postgres, service_role;



