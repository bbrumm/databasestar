-- Video 358: Your Table Change Will Break Something You Can't See
-- Demo queries for Oracle, in the order they appear in the script.
-- Run "Video 358 - Sample Data - Oracle.sql" as the VIDEO358 user first.

-- =====================================================================
-- Section 1: The sample database
-- =====================================================================

SELECT * FROM customer;

SELECT * FROM orders;

-- Optional: show the view and function working before we look for them
SELECT * FROM vw_customer_orders;
SELECT customer_full_name(1) FROM dual;

-- =====================================================================
-- Section 4: Oracle
-- =====================================================================

-- Objects that depend on the CUSTOMER table
SELECT name, type
FROM all_dependencies
WHERE referenced_owner = 'VIDEO358'
  AND referenced_name = 'CUSTOMER'
  AND referenced_type = 'TABLE';

-- Foreign keys that point to CUSTOMER
SELECT c.table_name,
       c.constraint_name
FROM all_constraints c
JOIN all_constraints p
  ON p.owner = c.r_owner
 AND p.constraint_name = c.r_constraint_name
WHERE c.constraint_type = 'R'
  AND p.owner = 'VIDEO358'
  AND p.table_name = 'CUSTOMER';

-- ---------------------------------------------------------------------
-- Invalid objects demo: run this part connected as VIDEO358_COPY,
-- after running the sample data script as that user.
-- ---------------------------------------------------------------------

ALTER TABLE customer DROP COLUMN email;

SELECT object_name, object_type, status
FROM user_objects
WHERE status = 'INVALID';

-- Optional: see the error behind each invalid object.
-- Objects are only recompiled (and errors recorded) when they're next used or compiled.
ALTER VIEW vw_customer_orders COMPILE;
ALTER PROCEDURE get_customer_by_email COMPILE;
ALTER TRIGGER trg_customer_email_audit COMPILE;

SELECT name, type, line, text
FROM user_errors
ORDER BY name, sequence;

-- ---------------------------------------------------------------------
-- Back to the main VIDEO358 schema
-- ---------------------------------------------------------------------

-- What Oracle misses: search the source code for the table name
SELECT DISTINCT name, type
FROM all_source
WHERE owner = 'VIDEO358'
  AND UPPER(text) LIKE '%CUSTOMER%';
