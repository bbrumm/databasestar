-- Video 358: Your Table Change Will Break Something You Can't See
-- Demo queries for PostgreSQL, in the order they appear in the script.
-- Run "Video 358 - Sample Data - PostgreSQL.sql" first.

-- =====================================================================
-- Section 1: The sample database
-- =====================================================================

SELECT * FROM video358.customer;

SELECT * FROM video358.orders;

-- Optional: show each dependent object working before we look for them
SELECT * FROM video358.vw_customer_orders;
CALL video358.get_customer_by_email('olivia.chen@example.com', NULL);
SELECT video358.customer_full_name(1);
CALL video358.export_customer_emails();

-- =====================================================================
-- Section 5: PostgreSQL
-- =====================================================================

-- Views that use the table
SELECT view_schema, view_name
FROM information_schema.view_table_usage
WHERE table_schema = 'video358'
  AND table_name = 'customer';

-- Optional: views that use the email column specifically
SELECT view_schema, view_name, column_name
FROM information_schema.view_column_usage
WHERE table_schema = 'video358'
  AND table_name = 'customer'
  AND column_name = 'email';

-- Try to drop the column. PostgreSQL refuses, because the view depends on it.
ALTER TABLE video358.customer DROP COLUMN email;

-- Don't run this one on camera unless you mean it.
-- CASCADE drops the view along with the column.
-- ALTER TABLE video358.customer DROP COLUMN email CASCADE;

-- Foreign keys that point to customer
SELECT conname,
       conrelid::regclass AS referencing_table
FROM pg_constraint
WHERE contype = 'f'
  AND confrelid = 'video358.customer'::regclass;

-- Triggers on customer
SELECT tgname,
       tgfoid::regproc AS trigger_function
FROM pg_trigger
WHERE tgrelid = 'video358.customer'::regclass
  AND NOT tgisinternal;

-- Functions and procedures that mention customer (first version, ILIKE)
SELECT n.nspname AS schema_name,
       p.proname AS function_name
FROM pg_proc p
JOIN pg_namespace n
  ON n.oid = p.pronamespace
WHERE n.nspname NOT IN ('pg_catalog', 'information_schema')
  AND p.prosrc ILIKE '%customer%';

-- Tighter version: customer as a whole word only
SELECT n.nspname AS schema_name,
       p.proname AS function_name
FROM pg_proc p
JOIN pg_namespace n
  ON n.oid = p.pronamespace
WHERE n.nspname NOT IN ('pg_catalog', 'information_schema')
  AND p.prosrc ~* '\mcustomer\M';

-- =====================================================================
-- Section 6: What the catalog can't see
-- =====================================================================

-- pg_stat_statements is an extension. It needs
--   shared_preload_libraries = 'pg_stat_statements'
-- in postgresql.conf (then a restart), and then:
-- CREATE EXTENSION IF NOT EXISTS pg_stat_statements;

-- Run a few queries against customer first, so there's something to find
SELECT * FROM video358.vw_customer_orders WHERE customer_id = 3;
SELECT email FROM video358.customer WHERE last_name = 'Nguyen';

SELECT query, calls
FROM pg_stat_statements
WHERE query ILIKE '%customer%'
ORDER BY calls DESC
LIMIT 20;
