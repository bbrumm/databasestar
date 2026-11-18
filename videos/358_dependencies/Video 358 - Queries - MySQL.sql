-- Video 358: Your Table Change Will Break Something You Can't See
-- Demo queries for MySQL 8.0, in the order they appear in the script.
-- Run "Video 358 - Sample Data - MySQL.sql" first.

USE video358;

-- =====================================================================
-- Section 1: The sample database
-- =====================================================================

SELECT * FROM customer;

SELECT * FROM orders;

-- Optional: show each dependent object working before we look for them
SELECT * FROM vw_customer_orders;
CALL get_customer_by_email('olivia.chen@example.com');
SELECT customer_full_name(1);
CALL export_customer_emails();

-- =====================================================================
-- Section 5: MySQL
-- =====================================================================

-- Views that use the table (needs MySQL 8.0.13 or later)
SELECT VIEW_SCHEMA, VIEW_NAME
FROM information_schema.VIEW_TABLE_USAGE
WHERE TABLE_SCHEMA = 'video358'
  AND TABLE_NAME = 'customer';

-- Foreign keys that point to customer
SELECT TABLE_NAME, CONSTRAINT_NAME, COLUMN_NAME
FROM information_schema.KEY_COLUMN_USAGE
WHERE REFERENCED_TABLE_SCHEMA = 'video358'
  AND REFERENCED_TABLE_NAME = 'customer';

-- Triggers on customer
SELECT TRIGGER_NAME, EVENT_MANIPULATION, ACTION_TIMING
FROM information_schema.TRIGGERS
WHERE EVENT_OBJECT_SCHEMA = 'video358'
  AND EVENT_OBJECT_TABLE = 'customer';

-- Procedures and functions that mention customer as a whole word
SELECT ROUTINE_NAME, ROUTINE_TYPE
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = 'video358'
  AND ROUTINE_DEFINITION REGEXP '\\bcustomer\\b';

-- MySQL lets you drop a column that a view uses.
-- Run this, then query the view to see it fail.
-- Run the sample data script again afterwards to put everything back.
ALTER TABLE customer DROP COLUMN email;

SELECT * FROM vw_customer_orders;

-- The trigger also fails, but only the next time a customer is updated
UPDATE customer SET last_name = 'Chen' WHERE customer_id = 1;
