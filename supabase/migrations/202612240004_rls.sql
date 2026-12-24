-- RLS, FORCE RLS, explicit grants, and security_invoker views.

CREATE OR REPLACE FUNCTION private.owns_company(p_company_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.companies c
    WHERE c.id = p_company_id
      AND c.owner_id = (SELECT auth.uid())
  );
$$;

REVOKE ALL ON FUNCTION private.owns_company(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.owns_company(uuid) TO authenticated, service_role;

DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'companies','branches','departments','employees','employee_secrets','assignments','transfers',
    'schedule_versions','exceptions','shift_instances','branch_tokens','sessions','policy_versions',
    'punch_attempts','location_evidence','punches','punch_revisions','intervals','reviews',
    'operational_days','alerts','audit_events','branch_periods','closures','report_runs','report_rows'
  ]
  LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY', t);
    EXECUTE format('REVOKE ALL ON TABLE public.%I FROM PUBLIC, anon, authenticated', t);
  END LOOP;
END;
$$;

-- companies: owner match
CREATE POLICY companies_owner_select ON public.companies
  FOR SELECT TO authenticated
  USING (owner_id = (SELECT auth.uid()));

CREATE POLICY companies_owner_insert ON public.companies
  FOR INSERT TO authenticated
  WITH CHECK (owner_id = (SELECT auth.uid()));

CREATE POLICY companies_owner_update ON public.companies
  FOR UPDATE TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

-- Dependent tables: company ownership
DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'branches','departments','employees','assignments','transfers',
    'schedule_versions','exceptions','shift_instances','sessions','policy_versions',
    'punch_attempts','location_evidence','punches','punch_revisions','intervals','reviews',
    'operational_days','alerts','audit_events','branch_periods','closures','report_runs','report_rows'
  ]
  LOOP
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR SELECT TO authenticated USING (private.owns_company(company_id))',
      t || '_owner_select', t
    );
  END LOOP;
END;
$$;

-- Limited manager writes on structural tables
DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['branches','departments','employees','assignments','schedule_versions','exceptions']
  LOOP
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR INSERT TO authenticated WITH CHECK (private.owns_company(company_id))',
      t || '_owner_insert', t
    );
    EXECUTE format(
      'CREATE POLICY %I ON public.%I FOR UPDATE TO authenticated USING (private.owns_company(company_id)) WITH CHECK (private.owns_company(company_id))',
      t || '_owner_update', t
    );
  END LOOP;
END;
$$;

-- Secrets and token digests: no client policies (deny by default with FORCE RLS)

GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;

GRANT SELECT, INSERT, UPDATE ON TABLE public.companies TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.branches TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.departments TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.employees TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.assignments TO authenticated;
GRANT SELECT ON TABLE public.transfers TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.schedule_versions TO authenticated;
GRANT SELECT, INSERT, UPDATE ON TABLE public.exceptions TO authenticated;
GRANT SELECT ON TABLE public.shift_instances TO authenticated;
GRANT SELECT ON TABLE public.sessions TO authenticated;
GRANT SELECT ON TABLE public.policy_versions TO authenticated;
GRANT SELECT ON TABLE public.punch_attempts TO authenticated;
GRANT SELECT ON TABLE public.location_evidence TO authenticated;
GRANT SELECT ON TABLE public.punches TO authenticated;
GRANT SELECT ON TABLE public.punch_revisions TO authenticated;
GRANT SELECT ON TABLE public.intervals TO authenticated;
GRANT SELECT ON TABLE public.reviews TO authenticated;
GRANT SELECT ON TABLE public.operational_days TO authenticated;
GRANT SELECT ON TABLE public.alerts TO authenticated;
GRANT SELECT ON TABLE public.audit_events TO authenticated;
GRANT SELECT ON TABLE public.branch_periods TO authenticated;
GRANT SELECT ON TABLE public.closures TO authenticated;
GRANT SELECT ON TABLE public.report_runs TO authenticated;
GRANT SELECT ON TABLE public.report_rows TO authenticated;

GRANT ALL ON TABLE public.companies TO service_role;
GRANT ALL ON TABLE public.branches TO service_role;
GRANT ALL ON TABLE public.departments TO service_role;
GRANT ALL ON TABLE public.employees TO service_role;
GRANT ALL ON TABLE public.employee_secrets TO service_role;
GRANT ALL ON TABLE public.assignments TO service_role;
GRANT ALL ON TABLE public.transfers TO service_role;
GRANT ALL ON TABLE public.schedule_versions TO service_role;
GRANT ALL ON TABLE public.exceptions TO service_role;
GRANT ALL ON TABLE public.shift_instances TO service_role;
GRANT ALL ON TABLE public.branch_tokens TO service_role;
GRANT ALL ON TABLE public.sessions TO service_role;
GRANT ALL ON TABLE public.policy_versions TO service_role;
GRANT ALL ON TABLE public.punch_attempts TO service_role;
GRANT ALL ON TABLE public.location_evidence TO service_role;
GRANT ALL ON TABLE public.punches TO service_role;
GRANT ALL ON TABLE public.punch_revisions TO service_role;
GRANT ALL ON TABLE public.intervals TO service_role;
GRANT ALL ON TABLE public.reviews TO service_role;
GRANT ALL ON TABLE public.operational_days TO service_role;
GRANT ALL ON TABLE public.alerts TO service_role;
GRANT ALL ON TABLE public.audit_events TO service_role;
GRANT ALL ON TABLE public.branch_periods TO service_role;
GRANT ALL ON TABLE public.closures TO service_role;
GRANT ALL ON TABLE public.report_runs TO service_role;
GRANT ALL ON TABLE public.report_rows TO service_role;

GRANT ALL ON TABLE private.punch_challenges TO service_role, postgres;
GRANT ALL ON TABLE private.punch_rate_limits TO service_role, postgres;

CREATE VIEW public.manager_employees
WITH (security_invoker = true) AS
SELECT company_id, id, employee_code, name, archived_at, version, created_at, updated_at
FROM public.employees;

CREATE VIEW public.manager_branch_tokens
WITH (security_invoker = true) AS
SELECT company_id, id, branch_id, issued_at, revoked_at
FROM public.branch_tokens;

REVOKE ALL ON TABLE public.manager_employees FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.manager_branch_tokens FROM PUBLIC, anon;
GRANT SELECT ON TABLE public.manager_employees TO authenticated, service_role;
GRANT SELECT ON TABLE public.manager_branch_tokens TO authenticated, service_role;

-- View on tokens would still be blocked by RLS with no policy. Add select policy without exposing digest via table grant.
-- manager_branch_tokens reads branch_tokens; grant SELECT on the view only, plus a column-safe policy needs table access.
-- Grant SELECT on branch_tokens to the view owner path: security_invoker requires the caller to SELECT the base table.
-- Keep digest hidden by granting SELECT only on non-secret columns.
GRANT SELECT (company_id, id, branch_id, issued_at, revoked_at) ON public.branch_tokens TO authenticated;
CREATE POLICY branch_tokens_owner_select ON public.branch_tokens
  FOR SELECT TO authenticated
  USING (private.owns_company(company_id));

-- employee_secrets remain ungranted to authenticated.
