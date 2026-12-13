-- Video 369 - How to Prove Your SQL Query Is Actually Faster
-- Measure: run a query 5 times, drop the first, compare medians (PostgreSQL)
--
-- measure_query() runs EXPLAIN (ANALYZE, BUFFERS) on a query N times and
-- returns one row per run: execution time, buffers (hit = from memory,
-- read = from disk) and rows returned.

CREATE OR REPLACE FUNCTION measure_query(p_label TEXT, p_sql TEXT, p_runs INT DEFAULT 5)
RETURNS TABLE (label TEXT, run_no INT, exec_ms NUMERIC, shared_hit BIGINT, shared_read BIGINT, rows_returned BIGINT)
LANGUAGE plpgsql AS $$
DECLARE
  plan JSON;
BEGIN
  FOR i IN 1..p_runs LOOP
    EXECUTE 'EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON) ' || p_sql INTO plan;
    label         := p_label;
    run_no        := i;
    exec_ms       := round((plan->0->>'Execution Time')::NUMERIC, 1);
    shared_hit    := (plan->0->'Plan'->>'Shared Hit Blocks')::BIGINT;
    shared_read   := (plan->0->'Plan'->>'Shared Read Blocks')::BIGINT;
    rows_returned := (plan->0->'Plan'->>'Actual Rows')::BIGINT;
    RETURN NEXT;
  END LOOP;
END;
$$;

DROP TABLE IF EXISTS measurements;
CREATE TABLE measurements AS
SELECT * FROM measure_query('original', $q$
  SELECT date_trunc('month', o.order_date)::DATE AS order_month, count(*), sum(o.total_amount)
  FROM orders o
  WHERE o.customer_id IN (SELECT c.customer_id FROM customers c WHERE c.country = 'Australia')
    AND o.order_date >= DATE '2025-01-01' AND o.order_date < DATE '2026-01-01'
  GROUP BY order_month ORDER BY order_month
$q$);

INSERT INTO measurements
SELECT * FROM measure_query('fix', $q$
  SELECT date_trunc('month', o.order_date)::DATE AS order_month, count(*), sum(o.total_amount)
  FROM orders o
  WHERE EXISTS (SELECT 1 FROM customers c WHERE c.customer_id = o.customer_id AND c.country = 'Australia')
    AND o.order_date >= DATE '2025-01-01' AND o.order_date < DATE '2026-01-01'
  GROUP BY order_month ORDER BY order_month
$q$);

-- Every run (show the cold first run, then the steady ones)
SELECT * FROM measurements ORDER BY label DESC, run_no;

-- The proof: drop run 1, median of the rest
SELECT
  label,
  round(percentile_cont(0.5) WITHIN GROUP (ORDER BY exec_ms)::NUMERIC, 1) AS median_ms,
  percentile_cont(0.5) WITHIN GROUP (ORDER BY shared_hit + shared_read)   AS median_buffers,
  max(rows_returned)                                                      AS rows_returned
FROM measurements
WHERE run_no > 1
GROUP BY label
ORDER BY label DESC;
