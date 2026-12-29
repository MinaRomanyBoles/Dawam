BEGIN;
SELECT plan(26);

-- Worked examples use a 09:00-17:00 Cairo shift on 2026-03-02.
CREATE TEMP TABLE shift_win AS
SELECT
  private.cairo_ts('2026-03-02', '09:00') AS starts_at,
  private.cairo_ts('2026-03-02', '17:00') AS ends_at;

CREATE TEMP TABLE ex1 AS
SELECT private.compute_metrics(
  (SELECT starts_at FROM shift_win),
  (SELECT ends_at FROM shift_win),
  ARRAY[
    tstzrange(private.cairo_ts('2026-03-02', '09:15'), private.cairo_ts('2026-03-02', '12:00'), '[)'),
    tstzrange(private.cairo_ts('2026-03-02', '13:00'), private.cairo_ts('2026-03-02', '17:30'), '[)')
  ],
  'work', true, NULL
) AS m;

SELECT is((SELECT (m->>'recorded')::bigint FROM ex1), 26100000000::bigint, 'ex1 recorded 7:15');
SELECT is((SELECT (m->>'inside')::bigint FROM ex1), 24300000000::bigint, 'ex1 inside 6:45');
SELECT is((SELECT (m->>'after_shift')::bigint FROM ex1), 1800000000::bigint, 'ex1 overtime 0:30');
SELECT is((SELECT (m->>'shortfall')::bigint FROM ex1), 4500000000::bigint, 'ex1 shortfall 1:15');
SELECT is((SELECT (m->>'gap')::bigint FROM ex1), 3600000000::bigint, 'ex1 gap 1:00');
SELECT is((SELECT (m->>'late')::bigint FROM ex1), 900000000::bigint, 'ex1 late 15 min');

CREATE TEMP TABLE ex2 AS
SELECT private.compute_metrics(
  (SELECT starts_at FROM shift_win),
  (SELECT ends_at FROM shift_win),
  ARRAY[
    tstzrange(private.cairo_ts('2026-03-02', '09:00'), private.cairo_ts('2026-03-02', '13:00'), '[)'),
    tstzrange(private.cairo_ts('2026-03-02', '12:00'), private.cairo_ts('2026-03-02', '17:00'), '[)')
  ],
  'work', true, NULL
) AS m;

SELECT is((SELECT (m->>'recorded')::bigint FROM ex2), 28800000000::bigint, 'ex2 overlap counted once, 8:00');
SELECT is((SELECT (m->>'shortfall')::bigint FROM ex2), 0::bigint, 'ex2 no shortfall');

CREATE TEMP TABLE ex3 AS
SELECT private.compute_metrics(
  (SELECT starts_at FROM shift_win),
  (SELECT ends_at FROM shift_win),
  ARRAY[
    tstzrange(private.cairo_ts('2026-03-02', '09:00'), private.cairo_ts('2026-03-02', '16:00'), '[)'),
    tstzrange(private.cairo_ts('2026-03-02', '18:00'), private.cairo_ts('2026-03-02', '19:00'), '[)')
  ],
  'work', true, NULL
) AS m;

SELECT is((SELECT (m->>'early')::bigint FROM ex3), 3600000000::bigint, 'ex3 early leave 1:00 not cancelled by later return');
SELECT is((SELECT (m->>'shortfall')::bigint FROM ex3), 3600000000::bigint, 'ex3 shortfall 1:00 not offset by overtime');

CREATE TEMP TABLE ex5 AS
SELECT private.compute_metrics(
  (SELECT starts_at FROM shift_win),
  (SELECT ends_at FROM shift_win),
  ARRAY[
    tstzrange(private.cairo_ts('2026-03-02', '18:00'), private.cairo_ts('2026-03-02', '21:00'), '[)')
  ],
  'work', true, NULL
) AS m;

SELECT is((SELECT m->>'status' FROM ex5), 'absent', 'ex5 absent when no in-shift presence');
SELECT is((SELECT (m->>'shortfall')::bigint FROM ex5), 28800000000::bigint, 'ex5 full shortfall 8:00');

CREATE TEMP TABLE overnight AS
SELECT private.cairo_date(private.cairo_ts('2026-03-31', '22:00')) AS start_day,
       private.cairo_date(private.cairo_ts('2026-04-01', '06:00')) AS end_day;

CREATE TEMP TABLE ex4 AS
SELECT private.compute_metrics(
  (SELECT starts_at FROM shift_win),
  (SELECT ends_at FROM shift_win),
  ARRAY[
    tstzrange(private.cairo_ts('2026-03-02', '08:00'), private.cairo_ts('2026-03-02', '08:30'), '[)'),
    tstzrange(private.cairo_ts('2026-03-02', '09:20'), private.cairo_ts('2026-03-02', '17:00'), '[)')
  ],
  'work', true, NULL
) AS m;

SELECT is((SELECT (m->>'recorded')::bigint FROM ex4), 29400000000::bigint, 'ex4 recorded 8:10');
SELECT is((SELECT (m->>'inside')::bigint FROM ex4), 27600000000::bigint, 'ex4 inside 7:40');
SELECT is((SELECT (m->>'shortfall')::bigint FROM ex4), 1200000000::bigint, 'ex4 shortfall 0:20 from uncovered time');

CREATE TEMP TABLE ex6 AS
SELECT private.compute_metrics(
  (SELECT starts_at FROM shift_win),
  (SELECT ends_at FROM shift_win),
  ARRAY[
    tstzrange(private.cairo_ts('2026-03-02', '09:00'), private.cairo_ts('2026-03-02', '11:00'), '[)')
  ],
  'mission', true, NULL
) AS m;

SELECT is((SELECT (m->>'recorded')::bigint FROM ex6), 7200000000::bigint, 'ex6 mission recorded 2:00');
SELECT is((SELECT (m->>'shortfall')::bigint FROM ex6), 21600000000::bigint, 'ex6 mission shortfall 6:00 without auto fill');
SELECT is((SELECT (m->>'covered')::bigint FROM ex6), 7200000000::bigint, 'ex6 mission covers only completed hours');
SELECT is((SELECT (m->>'off_day')::bigint FROM ex6), 0::bigint, 'ex6 mission hours are not off-day work');
SELECT is((SELECT (m->>'partial')::boolean FROM ex6), false, 'ex6 complete mission pair is not partial');

CREATE TEMP TABLE ex6_none AS
SELECT private.compute_metrics(
  (SELECT starts_at FROM shift_win),
  (SELECT ends_at FROM shift_win),
  ARRAY[]::tstzrange[],
  'mission', true, NULL
) AS m;
SELECT is((SELECT (m->>'covered')::bigint FROM ex6_none), 28800000000::bigint, 'mission without punches covers eight hours');
SELECT is((SELECT (m->>'recorded')::bigint FROM ex6_none), 0::bigint, 'mission without punches records zero');

CREATE TEMP TABLE ex6_partial AS
SELECT private.compute_metrics(
  (SELECT starts_at FROM shift_win),
  (SELECT ends_at FROM shift_win),
  ARRAY[]::tstzrange[],
  'mission', false, NULL
) AS m;
SELECT is((SELECT m->>'status' FROM ex6_partial), 'partial', 'incomplete mission with no completed span stays partial');
SELECT isnt((SELECT (m->>'covered')::bigint FROM ex6_partial), 28800000000::bigint, 'incomplete mission does not award remaining hours');

SELECT is((SELECT start_day FROM overnight), '2026-03-31'::date, 'overnight shift belongs to Cairo start date');
SELECT isnt((SELECT start_day FROM overnight), (SELECT end_day FROM overnight), 'overnight ends on the next Cairo date');

SELECT * FROM finish();
ROLLBACK;
