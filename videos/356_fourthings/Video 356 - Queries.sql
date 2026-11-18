-- Video 356: 4 Things Already Slowing Down Your Queries
-- Demo queries for PostgreSQL, in the order they appear in the script.
-- Run "Video 356 - Sample Data.sql" first.

-- =====================================================================
-- Section 1: One Database, Two Versions
-- =====================================================================

-- The report query on version A (spend per category for March 2026)
EXPLAIN ANALYZE
SELECT LOWER(TRIM(ol.category)) AS category,
       SUM(ol.quantity::integer * ol.unit_price::numeric(10,2)) AS total_spend
FROM store_a.order_lines ol
JOIN store_a.order_attributes oa
  ON oa.order_id = ol.order_id
 AND oa.attribute_name = 'order_date'
WHERE TO_DATE(oa.attribute_value, 'DD/MM/YYYY') >= DATE '2026-03-01'
  AND TO_DATE(oa.attribute_value, 'DD/MM/YYYY') < DATE '2026-04-01'
GROUP BY LOWER(TRIM(ol.category))
ORDER BY total_spend DESC;

-- The usual fix: add an index, then run the query above again
CREATE INDEX idx_order_attributes_value
ON store_a.order_attributes (attribute_name, attribute_value);

-- Put version A back the way it was
DROP INDEX store_a.idx_order_attributes_value;

-- =====================================================================
-- Thing 1: Use the database the way it's meant to be used
-- =====================================================================

-- One order in version A is several rows
SELECT order_id, attribute_name, attribute_value
FROM store_a.order_attributes
WHERE order_id = 1001;

-- Getting the details back together needs a join for each one
EXPLAIN ANALYZE
SELECT d.order_id,
       d.attribute_value AS order_date,
       s.attribute_value AS status,
       sm.attribute_value AS shipping_method
FROM store_a.order_attributes d
JOIN store_a.order_attributes s
  ON s.order_id = d.order_id AND s.attribute_name = 'status'
JOIN store_a.order_attributes sm
  ON sm.order_id = d.order_id AND sm.attribute_name = 'shipping_method'
WHERE d.attribute_name = 'order_date';

-- The same question in version B
EXPLAIN ANALYZE
SELECT order_id, order_date, status, shipping_method
FROM store_b.orders;

-- =====================================================================
-- Thing 2: Normalise it
-- =====================================================================

-- The customers that appear on the most rows in version A
SELECT customer_email, COUNT(*) AS rows_for_this_customer
FROM store_a.order_lines
GROUP BY customer_email
ORDER BY rows_for_this_customer DESC
LIMIT 5;

-- How many rows we'd need to update if that customer moved
-- (replace the email with the top one from the query above)
SELECT COUNT(*)
FROM store_a.order_lines
WHERE customer_email = 'customer1@example.com';

-- Compare the total size of the two versions (tables and indexes)
SELECT n.nspname AS schema_name,
       pg_size_pretty(SUM(pg_total_relation_size(c.oid))) AS total_size
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname IN ('store_a', 'store_b')
  AND c.relkind = 'r'
GROUP BY n.nspname;

-- =====================================================================
-- Thing 3: Choose the right data types
-- =====================================================================

-- The data types in both versions
SELECT table_schema, table_name, column_name, data_type
FROM information_schema.columns
WHERE table_schema IN ('store_a', 'store_b')
  AND column_name IN ('attribute_value', 'unit_price', 'quantity', 'order_date')
ORDER BY table_schema, table_name, column_name;

-- Orders from March 2026 in version A (the text has to be converted on every row)
EXPLAIN ANALYZE
SELECT COUNT(*)
FROM store_a.order_attributes
WHERE attribute_name = 'order_date'
  AND TO_DATE(attribute_value, 'DD/MM/YYYY') >= DATE '2026-03-01'
  AND TO_DATE(attribute_value, 'DD/MM/YYYY') < DATE '2026-04-01';

-- The same question in version B
EXPLAIN ANALYZE
SELECT COUNT(*)
FROM store_b.orders
WHERE order_date >= DATE '2026-03-01'
  AND order_date < DATE '2026-04-01';

-- =====================================================================
-- Thing 4: Build it around the questions
-- =====================================================================

-- The category as typed in version A. The brackets show the trailing space.
SELECT '[' || category || ']' AS category, COUNT(*) AS lines
FROM store_a.order_lines
GROUP BY category
ORDER BY category;

-- The report in version B
SELECT c.category_name,
       SUM(ol.quantity * ol.unit_price) AS total_spend
FROM store_b.order_lines ol
JOIN store_b.orders o ON o.order_id = ol.order_id
JOIN store_b.products p ON p.product_id = ol.product_id
JOIN store_b.categories c ON c.category_id = p.category_id
WHERE o.order_date >= DATE '2026-03-01'
  AND o.order_date < DATE '2026-04-01'
GROUP BY c.category_name
ORDER BY total_spend DESC;

-- =====================================================================
-- The Proof: the same query on both versions
-- =====================================================================

-- Version A
EXPLAIN ANALYZE
SELECT LOWER(TRIM(ol.category)) AS category,
       SUM(ol.quantity::integer * ol.unit_price::numeric(10,2)) AS total_spend
FROM store_a.order_lines ol
JOIN store_a.order_attributes oa
  ON oa.order_id = ol.order_id
 AND oa.attribute_name = 'order_date'
WHERE TO_DATE(oa.attribute_value, 'DD/MM/YYYY') >= DATE '2026-03-01'
  AND TO_DATE(oa.attribute_value, 'DD/MM/YYYY') < DATE '2026-04-01'
GROUP BY LOWER(TRIM(ol.category))
ORDER BY total_spend DESC;

-- Version B
EXPLAIN ANALYZE
SELECT c.category_name,
       SUM(ol.quantity * ol.unit_price) AS total_spend
FROM store_b.order_lines ol
JOIN store_b.orders o ON o.order_id = ol.order_id
JOIN store_b.products p ON p.product_id = ol.product_id
JOIN store_b.categories c ON c.category_id = p.category_id
WHERE o.order_date >= DATE '2026-03-01'
  AND o.order_date < DATE '2026-04-01'
GROUP BY c.category_name
ORDER BY total_spend DESC;
