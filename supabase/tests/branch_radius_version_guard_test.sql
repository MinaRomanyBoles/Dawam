BEGIN;
SELECT plan(8);

-- Seed isolated owner, company, and branch with custom radius 120m
INSERT INTO auth.users (id, email)
VALUES ('f0330000-0000-0000-0000-000000000001', 'vguard-owner@example.test');

SELECT set_config('request.jwt.claims', json_build_object('sub', 'f0330000-0000-0000-0000-000000000001', 'role', 'authenticated')::text, true);
SELECT set_config('request.jwt.claim.sub', 'f0330000-0000-0000-0000-000000000001', true);

CREATE TEMP TABLE _vg_ids (comp_id uuid, branch_id uuid);
DO $$
DECLARE
  v_comp uuid;
  v_br jsonb;
BEGIN
  v_comp := (public.manage_organization(NULL, 'company', jsonb_build_object('name', 'Version Guard Co'))->>'id')::uuid;
  v_br := public.manage_organization(v_comp, 'branch', jsonb_build_object(
    'name', 'Guarded Branch',
    'latitude', 30.0444,
    'longitude', 31.2357,
    'verification_radius_m', 120
  ));
  INSERT INTO _vg_ids VALUES (v_comp, (v_br->>'id')::uuid);
END $$;

-- 1. Branch created with radius 120 and version 1
SELECT is(
  (SELECT verification_radius_m || ':' || version FROM public.branches WHERE id = (SELECT branch_id FROM _vg_ids)),
  '120:1',
  'branch starts with custom radius 120 and version 1'
);

-- 2. Updating radius with NULL expected_version is REJECTED with version_required
SELECT throws_ok(
  $$SELECT public.manage_organization(
      (SELECT comp_id FROM _vg_ids),
      'branch',
      jsonb_build_object('id', (SELECT branch_id FROM _vg_ids), 'name', 'Guarded Branch', 'verification_radius_m', 50),
      NULL
    )$$,
  'P0001',
  'version_required',
  'radius edit without expected_version fails closed with version_required'
);

-- 3. Saved custom radius 120 and version 1 remain completely untouched
SELECT is(
  (SELECT verification_radius_m || ':' || version FROM public.branches WHERE id = (SELECT branch_id FROM _vg_ids)),
  '120:1',
  'rejected radius edit without version does not overwrite 120 with 50'
);

-- 4. Legacy update omitting verification_radius_m still succeeds without expected_version
SELECT is(
  (public.manage_organization(
    (SELECT comp_id FROM _vg_ids),
    'branch',
    jsonb_build_object('id', (SELECT branch_id FROM _vg_ids), 'name', 'Legacy Renamed Branch'),
    NULL
  )->>'verification_radius_m')::integer,
  120,
  'legacy branch update omitting verification_radius_m succeeds and preserves 120m'
);

-- 5. Branch version incremented to 2 while preserving 120m
SELECT is(
  (SELECT name || ':' || verification_radius_m || ':' || version FROM public.branches WHERE id = (SELECT branch_id FROM _vg_ids)),
  'Legacy Renamed Branch:120:2',
  'legacy update incremented version to 2 and preserved radius 120'
);

-- 6. Radius edit with stale expected_version=1 fails with version_conflict
SELECT throws_ok(
  $$SELECT public.manage_organization(
      (SELECT comp_id FROM _vg_ids),
      'branch',
      jsonb_build_object('id', (SELECT branch_id FROM _vg_ids), 'name', 'Legacy Renamed Branch', 'verification_radius_m', 75),
      1
    )$$,
  'P0001',
  'version_conflict',
  'stale expected_version fails with version_conflict'
);

-- 7. Radius edit with exact expected_version=2 succeeds and returns authoritative radius and version
SELECT is(
  (SELECT (res->>'verification_radius_m') || ':' || (res->>'version')
   FROM (SELECT public.manage_organization(
     (SELECT comp_id FROM _vg_ids),
     'branch',
     jsonb_build_object('id', (SELECT branch_id FROM _vg_ids), 'name', 'Legacy Renamed Branch', 'verification_radius_m', 75),
     2
   ) AS res) q),
  '75:3',
  'matching expected_version updates radius to 75 and returns version 3'
);

-- 8. Persisted row matches authoritative response
SELECT is(
  (SELECT verification_radius_m || ':' || version FROM public.branches WHERE id = (SELECT branch_id FROM _vg_ids)),
  '75:3',
  'persisted branch reflects updated radius 75 and version 3'
);

SELECT * FROM finish();
ROLLBACK;
