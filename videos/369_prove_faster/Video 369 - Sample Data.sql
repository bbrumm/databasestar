-- Video 369 - How to Prove Your SQL Query Is Actually Faster
-- Sample data: tables and test data (PostgreSQL)
--
-- Run with psql. Change the two row counts to switch between the
-- small test (Part 4 "it wins on 1,000 rows") and the realistic size.
--   Small:     \set num_customers 1000    \set num_orders 1000
--   Realistic: \set num_customers 200000  \set num_orders 5000000

\set num_customers 200000
\set num_orders 5000000

DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS customers;

CREATE TABLE customers (
  customer_id   INT PRIMARY KEY,
  customer_name TEXT NOT NULL,
  country       TEXT NOT NULL,
  signup_date   DATE NOT NULL
);

CREATE TABLE orders (
  order_id     BIGINT PRIMARY KEY,
  customer_id  INT NOT NULL REFERENCES customers (customer_id),
  order_date   DATE NOT NULL,
  status       TEXT NOT NULL,
  total_amount NUMERIC(10,2) NOT NULL
);

-- 50 countries, so each country has about 2% of customers.
-- Australia is country 1.
INSERT INTO customers (customer_id, customer_name, country, signup_date)
SELECT
  c,
  'Customer ' || c,
  CASE WHEN c % 50 = 0 THEN 'Australia' ELSE 'Country ' || (c % 50) END,
  DATE '2020-01-01' + (random() * 1800)::INT
FROM generate_series(1, :num_customers) AS c;

-- Orders spread over 2022 to 2025 (four years).
INSERT INTO orders (order_id, customer_id, order_date, status, total_amount)
SELECT
  o,
  1 + (random() * (:num_customers - 1))::INT,
  DATE '2022-01-01' + (random() * 1460)::INT,
  (ARRAY['Shipped','Shipped','Shipped','Pending','Cancelled'])[1 + (random() * 4)::INT],
  round((10 + random() * 490)::NUMERIC, 2)
FROM generate_series(1, :num_orders) AS o;

-- Up-to-date statistics so the optimiser plans with real numbers.
VACUUM ANALYZE customers;
VACUUM ANALYZE orders;

SELECT
  (SELECT count(*) FROM customers) AS customers,
  (SELECT count(*) FROM orders)    AS orders,
  pg_size_pretty(pg_total_relation_size('orders')) AS orders_size;
