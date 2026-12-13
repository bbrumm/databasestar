-- Video 369 - How to Prove Your SQL Query Is Actually Faster
-- Demo queries (PostgreSQL)
--
-- The question: monthly order count and revenue in 2025 for Australian customers.

-------------------------------------------------------------------------------
-- ORIGINAL (the "slow" query)
-------------------------------------------------------------------------------
SELECT
  date_trunc('month', o.order_date)::DATE AS order_month,
  count(*)                                AS num_orders,
  sum(o.total_amount)                     AS revenue
FROM orders o
WHERE o.customer_id IN (
    SELECT c.customer_id
    FROM customers c
    WHERE c.country = 'Australia'
  )
  AND o.order_date >= DATE '2025-01-01'
  AND o.order_date <  DATE '2026-01-01'
GROUP BY order_month
ORDER BY order_month;

-------------------------------------------------------------------------------
-- THE "FIX" (looks faster on a single run, but isn't)
-- The common advice: "replace IN with EXISTS, it's faster".
-- PostgreSQL turns both into the same semi join, so the plan is identical.
-------------------------------------------------------------------------------
SELECT
  date_trunc('month', o.order_date)::DATE AS order_month,
  count(*)                                AS num_orders,
  sum(o.total_amount)                     AS revenue
FROM orders o
WHERE EXISTS (
    SELECT 1
    FROM customers c
    WHERE c.customer_id = o.customer_id
      AND c.country = 'Australia'
  )
  AND o.order_date >= DATE '2025-01-01'
  AND o.order_date <  DATE '2026-01-01'
GROUP BY order_month
ORDER BY order_month;

-------------------------------------------------------------------------------
-- PART 2: cost estimate vs real measurement
-------------------------------------------------------------------------------
-- Estimate only (nothing runs):
EXPLAIN
SELECT date_trunc('month', o.order_date)::DATE AS order_month, count(*), sum(o.total_amount)
FROM orders o
WHERE o.customer_id IN (SELECT c.customer_id FROM customers c WHERE c.country = 'Australia')
  AND o.order_date >= DATE '2025-01-01' AND o.order_date < DATE '2026-01-01'
GROUP BY order_month ORDER BY order_month;

-- Real run with buffers (time moves between runs, buffers stay steady):
EXPLAIN (ANALYZE, BUFFERS)
SELECT date_trunc('month', o.order_date)::DATE AS order_month, count(*), sum(o.total_amount)
FROM orders o
WHERE o.customer_id IN (SELECT c.customer_id FROM customers c WHERE c.country = 'Australia')
  AND o.order_date >= DATE '2025-01-01' AND o.order_date < DATE '2026-01-01'
GROUP BY order_month ORDER BY order_month;

EXPLAIN (ANALYZE, BUFFERS)
SELECT date_trunc('month', o.order_date)::DATE AS order_month, count(*), sum(o.total_amount)
FROM orders o
WHERE EXISTS (SELECT 1 FROM customers c WHERE c.customer_id = o.customer_id AND c.country = 'Australia')
  AND o.order_date >= DATE '2025-01-01' AND o.order_date < DATE '2026-01-01'
GROUP BY order_month ORDER BY order_month;

-------------------------------------------------------------------------------
-- PART 4: the genuine fix (for contrast)
-- An index that matches the join and the date filter, and covers the amount,
-- so PostgreSQL can read only the Australian customers' 2025 orders.
-------------------------------------------------------------------------------
CREATE INDEX idx_customers_country ON customers (country, customer_id);
CREATE INDEX idx_orders_customer_date ON orders (customer_id, order_date) INCLUDE (total_amount);
VACUUM ANALYZE customers;
VACUUM ANALYZE orders;

-- Then rerun the routine (Video 369 - Measure.sql) on the original query.

-- To reset before re-recording:
-- DROP INDEX IF EXISTS idx_customers_country;
-- DROP INDEX IF EXISTS idx_orders_customer_date;
