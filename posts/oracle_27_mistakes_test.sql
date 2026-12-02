/*
================================================================================
 27 Mistakes That Slow Down Your Oracle Database - test script
================================================================================
 Runs every example from "27 Oracle Mistakes - Content.md": the mistake, then
 the fix, with an execution plan or a timing for each so you can compare them.

 Written for Oracle 19c and later.

 HOW TO RUN
   SQL*Plus or SQLcl:  @oracle_27_mistakes_test.sql
   SQL Developer:      open the file and use Run Script (F5), not Run Statement

 RUN IT IN A SCRATCH SCHEMA. The setup drops and recreates tables called
 CUSTOMERS, PRODUCTS, ORDERS, ORDER_LINES and a few others. A safety check at
 the start stops the script if one of those tables already exists and wasn't
 created by this script.

 To make a scratch schema, run these as a DBA user (shown without semicolons
 so this comment doesn't confuse SQL*Plus):

   CREATE USER mistakes_test IDENTIFIED BY "ChooseAPassword1"
       DEFAULT TABLESPACE users QUOTA UNLIMITED ON users
   GRANT CREATE SESSION, CREATE TABLE, CREATE SEQUENCE, CREATE PROCEDURE, CREATE TYPE TO mistakes_test
     (CREATE SEQUENCE is needed because identity columns use a sequence behind the scenes)
   GRANT SELECT_CATALOG_ROLE TO mistakes_test
     (optional: lets the V$SQL query in Mistake 13 and the PGA check in 19 run)

 DATA VOLUMES
   The guide assumes 5,000,000 orders. This script defaults to a tenth of that
   so it runs comfortably on Oracle Free or a laptop. Change the DEFINE values
   below to scale up. Plans look the same either way; timing differences get
   bigger as the volumes grow.

 TO CLEAN UP
   Run the "drop objects from a previous run" block in the SETUP section on its
   own. It drops everything this script creates.
================================================================================
*/

SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 1000
SET SQLBLANKLINES ON
SET VERIFY OFF
SET FEEDBACK ON
SET TIMING OFF
SET DEFINE ON

DEFINE num_customers   = 50000
DEFINE num_orders      = 500000
DEFINE lines_per_order = 3
DEFINE num_products    = 2000
DEFINE num_feed_rows   = 50000

VARIABLE customer_id NUMBER
VARIABLE email       VARCHAR2(255)
VARIABLE order_id    NUMBER
VARIABLE page_offset NUMBER

EXEC :customer_id := 1001;
EXEC :email       := 'customer1235@acme.com';
EXEC :order_id    := 5000;
EXEC :page_offset := 0;

PROMPT
PROMPT ============================================================
PROMPT  SAFETY CHECK
PROMPT ============================================================

WHENEVER SQLERROR EXIT FAILURE
DECLARE
    l_comment user_tab_comments.comments%TYPE;
BEGIN
    FOR t IN (
        SELECT table_name
        FROM user_tables
        WHERE table_name IN ('CUSTOMERS', 'PRODUCTS', 'ORDERS', 'ORDER_LINES')
    ) LOOP
        SELECT comments INTO l_comment
        FROM user_tab_comments
        WHERE table_name = t.table_name;

        IF l_comment IS NULL OR l_comment <> 'Created by oracle_27_mistakes_test.sql' THEN
            RAISE_APPLICATION_ERROR(-20001,
                'Table ' || t.table_name || ' already exists and was not created by this script. '
                || 'Run the script in a scratch schema.');
        END IF;
    END LOOP;
END;
/
WHENEVER SQLERROR CONTINUE

PROMPT
PROMPT ============================================================
PROMPT  SETUP: drop objects from a previous run
PROMPT ============================================================

BEGIN
    FOR o IN (
        SELECT object_name, object_type
        FROM user_objects
        WHERE object_type IN ('PROCEDURE', 'FUNCTION')
        AND object_name IN (
            'TEST_SHOW_ELAPSED', 'PROCESS_ORDER', 'PROCESS_LINE',
            'APPLY_LOYALTY_DISCOUNT', 'LOG_IMPORT_ERROR', 'ARCHIVE_ORDERS',
            'ARCHIVE_ORDERS_LOOP', 'GET_CUSTOMER_TIER', 'GET_CUSTOMER_TIER_UDF',
            'GET_ORDERS_BY_STATUS', 'GET_ORDERS_BY_STATUS_CONCAT',
            'SET_ORDER_STATUS', 'SET_ORDER_STATUS_DYNAMIC',
            'SET_ORDER_STATUS_TYPO_TEST')
    ) LOOP
        EXECUTE IMMEDIATE 'DROP ' || o.object_type || ' ' || o.object_name;
    END LOOP;

    FOR o IN (SELECT type_name FROM user_types WHERE type_name = 'ORDER_ID_LIST') LOOP
        EXECUTE IMMEDIATE 'DROP TYPE order_id_list FORCE';
    END LOOP;

    FOR t IN (
        SELECT table_name
        FROM user_tables
        WHERE table_name IN (
            'ORDER_LINES', 'ORDERS', 'PRODUCTS', 'CUSTOMERS', 'ORDERS_ARCHIVE',
            'ORDER_IMPORT', 'EXTERNAL_ORDERS_FEED', 'IMPORT_ERRORS',
            'ERR$_ORDERS', 'ORDERS_STATUS_BACKUP')
    ) LOOP
        EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
    END LOOP;
END;
/

PROMPT
PROMPT ============================================================
PROMPT  SETUP: example tables (same as the guide)
PROMPT ============================================================

CREATE TABLE customers (
    customer_id      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_code    VARCHAR2(10)  NOT NULL,
    email            VARCHAR2(255) NOT NULL,
    country          VARCHAR2(50)  NOT NULL,
    lifetime_value   NUMBER(12,2),
    last_order_date  DATE
);

CREATE TABLE products (
    product_id    NUMBER PRIMARY KEY,
    product_name  VARCHAR2(200) NOT NULL,
    category      VARCHAR2(50)  NOT NULL
);

CREATE TABLE orders (
    order_id      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id   NUMBER NOT NULL REFERENCES customers (customer_id),
    order_date    DATE NOT NULL,
    status        VARCHAR2(20),
    total_amount  NUMBER(10,2) NOT NULL,
    notes         CLOB
);

CREATE TABLE order_lines (
    order_line_id  NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id       NUMBER NOT NULL REFERENCES orders (order_id),
    product_id     NUMBER NOT NULL REFERENCES products (product_id),
    quantity       NUMBER NOT NULL,
    unit_price     NUMBER(10,2) NOT NULL
);

COMMENT ON TABLE customers   IS 'Created by oracle_27_mistakes_test.sql';
COMMENT ON TABLE products    IS 'Created by oracle_27_mistakes_test.sql';
COMMENT ON TABLE orders      IS 'Created by oracle_27_mistakes_test.sql';
COMMENT ON TABLE order_lines IS 'Created by oracle_27_mistakes_test.sql';

-- Extra tables used by Mistakes 11, 14 and 23
CREATE TABLE orders_archive (
    order_id      NUMBER PRIMARY KEY,
    customer_id   NUMBER NOT NULL,
    order_date    DATE NOT NULL,
    status        VARCHAR2(20),
    total_amount  NUMBER(10,2) NOT NULL
);

CREATE TABLE external_orders_feed (
    customer_id   NUMBER,
    order_date    DATE,
    status        VARCHAR2(20),
    total_amount  NUMBER(10,2)
);

CREATE TABLE order_import (
    customer_id   NUMBER,
    order_date    DATE,
    status        VARCHAR2(20),
    total_amount  NUMBER(10,2)
);

CREATE TABLE import_errors (
    customer_id    NUMBER,
    error_message  VARCHAR2(4000),
    logged_at      DATE DEFAULT SYSDATE
);

PROMPT Loading sample data (this can take a minute or two)...

-- Customers. Emails are mixed case so Mistake 1's UPPER() search matters.
-- Codes look like numbers ('100001', '100002', ...) for Mistake 2.
INSERT INTO customers (customer_code, email, country, lifetime_value)
SELECT TO_CHAR(100000 + LEVEL),
       'Customer' || LEVEL || '@' ||
           CASE MOD(LEVEL, 5)
               WHEN 0 THEN 'Acme.com'
               WHEN 1 THEN 'example.com'
               WHEN 2 THEN 'mail.com'
               WHEN 3 THEN 'company.org'
               ELSE 'test.net'
           END,
       CASE MOD(LEVEL, 6)
           WHEN 0 THEN 'Australia'
           WHEN 1 THEN 'United States'
           WHEN 2 THEN 'United Kingdom'
           WHEN 3 THEN 'Canada'
           WHEN 4 THEN 'India'
           ELSE 'Germany'
       END,
       MOD(LEVEL * 13, 20000)
FROM dual
CONNECT BY LEVEL <= &num_customers;

INSERT INTO products (product_id, product_name, category)
SELECT LEVEL,
       'Product ' || LEVEL,
       CASE MOD(LEVEL, 8)
           WHEN 0 THEN 'Books'       WHEN 1 THEN 'Electronics'
           WHEN 2 THEN 'Garden'      WHEN 3 THEN 'Kitchen'
           WHEN 4 THEN 'Office'      WHEN 5 THEN 'Sports'
           WHEN 6 THEN 'Toys'        ELSE 'Clothing'
       END
FROM dual
CONNECT BY LEVEL <= &num_products;

-- Orders. customer_id values match the identity values 1..num_customers,
-- because the customers table was just created.
-- Status: mostly COMPLETED, a few hundred CANCELLED, some NULL (unprocessed).
-- Dates are spread from 2019 to late 2026.
INSERT INTO orders (customer_id, order_date, status, total_amount, notes)
SELECT MOD(LEVEL * 7919, &num_customers) + 1,
       DATE '2019-01-01' + MOD(LEVEL * 37, 2890),
       CASE
           WHEN MOD(LEVEL, 2000) = 0 THEN 'CANCELLED'
           WHEN MOD(LEVEL, 250)  = 1 THEN NULL
           ELSE 'COMPLETED'
       END,
       ROUND(10 + MOD(LEVEL * 31, 990) + MOD(LEVEL, 100) / 100, 2),
       CASE WHEN MOD(LEVEL, 10) = 0 THEN 'Customer requested gift wrapping.' END
FROM dual
CONNECT BY LEVEL <= &num_orders;

INSERT INTO order_lines (order_id, product_id, quantity, unit_price)
SELECT o.order_id,
       MOD(o.order_id * 13 + g.n * 101, &num_products) + 1,
       MOD(o.order_id + g.n, 5) + 1,
       ROUND(5 + MOD(o.order_id * g.n, 200) + 0.99, 2)
FROM orders o
CROSS JOIN (SELECT LEVEL AS n FROM dual CONNECT BY LEVEL <= &lines_per_order) g;

-- Older orders for Mistake 11. Order IDs don't overlap with orders.
INSERT INTO orders_archive (order_id, customer_id, order_date, status, total_amount)
SELECT order_id + 100000000, customer_id, order_date - 1500, 'COMPLETED', total_amount
FROM orders
WHERE MOD(order_id, 10) = 0;

-- Incoming feed for Mistakes 14 and 23. Every 1,000th row has a customer
-- that doesn't exist, so it fails the foreign key in Mistake 23.
INSERT INTO external_orders_feed (customer_id, order_date, status, total_amount)
SELECT CASE WHEN MOD(LEVEL, 1000) = 0 THEN 99999999
            ELSE MOD(LEVEL * 7, &num_customers) + 1
       END,
       DATE '2026-11-01' + MOD(LEVEL, 28),
       'COMPLETED',
       ROUND(20 + MOD(LEVEL * 17, 500), 2)
FROM dual
CONNECT BY LEVEL <= &num_feed_rows;

COMMIT;

CREATE INDEX customers_email_ix     ON customers (email);
CREATE INDEX customers_code_ix      ON customers (customer_code);
CREATE INDEX orders_cust_date_ix    ON orders (customer_id, order_date);
CREATE INDEX orders_status_ix       ON orders (status);
CREATE INDEX orders_archive_cust_ix ON orders_archive (customer_id);
-- Deliberately no index on order_lines.order_id (see Mistake 15).

PROMPT Gathering statistics...

-- ORDER_IMPORT is empty at this point, so its stats will say 0 rows (Mistake 14).
BEGIN
    FOR t IN (
        SELECT COLUMN_VALUE AS table_name
        FROM TABLE(sys.odcivarchar2list(
            'CUSTOMERS', 'PRODUCTS', 'ORDERS', 'ORDER_LINES',
            'ORDERS_ARCHIVE', 'EXTERNAL_ORDERS_FEED', 'ORDER_IMPORT'))
    ) LOOP
        DBMS_STATS.GATHER_TABLE_STATS(ownname => USER, tabname => t.table_name);
    END LOOP;
END;
/

SELECT table_name, num_rows
FROM user_tab_statistics
WHERE table_name IN ('CUSTOMERS', 'PRODUCTS', 'ORDERS', 'ORDER_LINES')
ORDER BY table_name;

PROMPT
PROMPT ============================================================
PROMPT  SETUP: helper and stand-in procedures
PROMPT ============================================================

-- Prints the elapsed time since p_start (a value from DBMS_UTILITY.GET_TIME).
CREATE OR REPLACE PROCEDURE test_show_elapsed (p_label IN VARCHAR2, p_start IN PLS_INTEGER)
IS
BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_label, 50, '.') || ' '
        || TO_CHAR((DBMS_UTILITY.GET_TIME - p_start) / 100, '9990.00') || ' s');
END;
/

-- Stand-ins for "whatever your code does with each row" in the guide.
CREATE OR REPLACE PROCEDURE process_order (
    p_order_id IN NUMBER, p_customer_id IN NUMBER, p_total IN NUMBER)
IS
    l_dummy NUMBER;
BEGIN
    l_dummy := p_total * 1.1;
END;
/

CREATE OR REPLACE PROCEDURE process_line (p_order_line_id IN NUMBER, p_category IN VARCHAR2)
IS
    l_dummy PLS_INTEGER;
BEGIN
    l_dummy := LENGTH(p_category);
END;
/

CREATE OR REPLACE PROCEDURE apply_loyalty_discount (p_customer_id IN NUMBER)
IS
BEGIN
    NULL;
END;
/

CREATE OR REPLACE PROCEDURE log_import_error (p_customer_id IN NUMBER, p_message IN VARCHAR2)
IS
BEGIN
    INSERT INTO import_errors (customer_id, error_message)
    VALUES (p_customer_id, p_message);
END;
/


PROMPT
PROMPT ############################################################
PROMPT  PART 1: MISTAKES THAT STOP ORACLE USING YOUR INDEX
PROMPT  Compare the plans: TABLE ACCESS FULL vs INDEX RANGE SCAN
PROMPT ############################################################

PROMPT
PROMPT ---------- Mistake 1: Function on an indexed column ==========
PROMPT >> MISTAKE: UPPER(email) can't use customers_email_ix

EXPLAIN PLAN FOR
SELECT customer_id, email, country
FROM customers
WHERE UPPER(email) = UPPER(:email);

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> FIX: function-based index on UPPER(email)

CREATE INDEX customers_email_upper_ix ON customers (UPPER(email));

EXPLAIN PLAN FOR
SELECT customer_id, email, country
FROM customers
WHERE UPPER(email) = UPPER(:email);

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> Run it: should return one row
SELECT customer_id, email, country
FROM customers
WHERE UPPER(email) = UPPER(:email);


PROMPT
PROMPT ---------- Mistake 2: Implicit data type conversion ==========
PROMPT >> MISTAKE: look for filter(TO_NUMBER("CUSTOMER_CODE")=100234) in the predicates

EXPLAIN PLAN FOR
SELECT customer_id, email
FROM customers
WHERE customer_code = 100234;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> FIX: compare a string to a string

EXPLAIN PLAN FOR
SELECT customer_id, email
FROM customers
WHERE customer_code = '100234';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));


PROMPT
PROMPT ---------- Mistake 3: NVL on a column in the WHERE clause ==========
PROMPT >> MISTAKE

EXPLAIN PLAN FOR
SELECT order_id, customer_id, order_date
FROM orders
WHERE NVL(status, 'PENDING') = 'PENDING';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> Rewriting with OR ... IS NULL still can't find NULLs in orders_status_ix

EXPLAIN PLAN FOR
SELECT order_id, customer_id, order_date
FROM orders
WHERE status = 'PENDING' OR status IS NULL;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> FIX (option 2): index the exact expression

CREATE INDEX orders_status_nvl_ix ON orders (NVL(status, 'PENDING'));

EXPLAIN PLAN FOR
SELECT order_id, customer_id, order_date
FROM orders
WHERE NVL(status, 'PENDING') = 'PENDING';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> FIX (option 1, preferred): fix the data, then a plain index works

DROP INDEX orders_status_nvl_ix;

UPDATE orders SET status = 'PENDING' WHERE status IS NULL;
COMMIT;

ALTER TABLE orders MODIFY status DEFAULT 'PENDING' NOT NULL;

EXEC DBMS_STATS.GATHER_TABLE_STATS(ownname => USER, tabname => 'ORDERS', method_opt => 'FOR COLUMNS status SIZE 254');

EXPLAIN PLAN FOR
SELECT order_id, customer_id, order_date
FROM orders
WHERE status = 'PENDING';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));


PROMPT
PROMPT ---------- Mistake 4: Leading wildcard in LIKE ==========
PROMPT >> MISTAKE

EXPLAIN PLAN FOR
SELECT customer_id, email
FROM customers
WHERE email LIKE '%@Acme.com';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> FIX: indexed virtual column for the domain

ALTER TABLE customers ADD (
    email_domain VARCHAR2(255)
        GENERATED ALWAYS AS (CAST(LOWER(SUBSTR(email, INSTR(email, '@') + 1)) AS VARCHAR2(255))) VIRTUAL
);

CREATE INDEX customers_email_domain_ix ON customers (email_domain);

EXEC DBMS_STATS.GATHER_TABLE_STATS(ownname => USER, tabname => 'CUSTOMERS');

EXPLAIN PLAN FOR
SELECT customer_id, email
FROM customers
WHERE email_domain = 'acme.com';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> Note: one in five sample customers is at acme.com, so the optimizer may
PROMPT >> still prefer a full scan here. A rarer domain shows the index being used:

UPDATE customers
SET email = 'Rare' || customer_id || '@rare-domain.com'
WHERE customer_id <= 20;
COMMIT;

EXEC DBMS_STATS.GATHER_TABLE_STATS(ownname => USER, tabname => 'CUSTOMERS', method_opt => 'FOR COLUMNS email_domain SIZE 254');

EXPLAIN PLAN FOR
SELECT customer_id, email
FROM customers
WHERE email_domain = 'rare-domain.com';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));


PROMPT
PROMPT ---------- Mistake 5: Filtering on the second column of a composite index ==========
PROMPT >> MISTAKE: orders_cust_date_ix leads with customer_id
PROMPT >> (one day of orders here; for a whole month the optimizer may still prefer a full scan)

EXPLAIN PLAN FOR
SELECT order_id, customer_id, total_amount
FROM orders
WHERE order_date >= DATE '2026-11-01'
AND   order_date <  DATE '2026-11-02';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> FIX: an index that leads with order_date

CREATE INDEX orders_date_ix ON orders (order_date);

EXPLAIN PLAN FOR
SELECT order_id, customer_id, total_amount
FROM orders
WHERE order_date >= DATE '2026-11-01'
AND   order_date <  DATE '2026-11-02';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));


PROMPT
PROMPT ############################################################
PROMPT  PART 2: QUERY SHAPE MISTAKES
PROMPT ############################################################

PROMPT
PROMPT ---------- Mistake 6: SELECT * ==========
PROMPT >> MISTAKE: TABLE ACCESS BY INDEX ROWID for every row, including the CLOB

EXPLAIN PLAN FOR
SELECT *
FROM orders
WHERE customer_id = :customer_id
ORDER BY order_date DESC;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> FIX: name the columns, plus a covering index (no table access at all)

CREATE INDEX orders_cust_date_amt_ix
    ON orders (customer_id, order_date, total_amount, order_id);

EXPLAIN PLAN FOR
SELECT order_id, order_date, total_amount
FROM orders
WHERE customer_id = :customer_id
ORDER BY order_date DESC;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));


PROMPT
PROMPT ---------- Mistake 7: NOT IN with a subquery ==========
PROMPT >> MISTAKE

EXPLAIN PLAN FOR
SELECT p.product_id, p.product_name
FROM products p
WHERE p.product_id NOT IN (
    SELECT ol.product_id
    FROM order_lines ol
);

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> FIX: NOT EXISTS (compare the anti-join operation with the one above)

EXPLAIN PLAN FOR
SELECT p.product_id, p.product_name
FROM products p
WHERE NOT EXISTS (
    SELECT 1
    FROM order_lines ol
    WHERE ol.product_id = p.product_id
);

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> The NULL trap: NOT IN returns no rows at all if the subquery returns a NULL

SELECT COUNT(*) AS not_in_with_null
FROM products p
WHERE p.product_id NOT IN (SELECT 1 FROM dual UNION ALL SELECT NULL FROM dual);


PROMPT
PROMPT ---------- Mistake 8: Scalar subqueries in the SELECT list ==========
PROMPT >> MISTAKE

EXPLAIN PLAN FOR
SELECT c.customer_id,
       c.email,
       (SELECT COUNT(*)
        FROM orders o
        WHERE o.customer_id = c.customer_id) AS order_count,
       (SELECT SUM(o.total_amount)
        FROM orders o
        WHERE o.customer_id = c.customer_id) AS total_spent,
       (SELECT MAX(o.order_date)
        FROM orders o
        WHERE o.customer_id = c.customer_id) AS last_order
FROM customers c
WHERE c.country = 'Australia';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> FIX: join to a grouped subquery

EXPLAIN PLAN FOR
SELECT c.customer_id,
       c.email,
       NVL(o.order_count, 0) AS order_count,
       NVL(o.total_spent, 0) AS total_spent,
       o.last_order
FROM customers c
LEFT JOIN (
    SELECT customer_id,
           COUNT(*)          AS order_count,
           SUM(total_amount) AS total_spent,
           MAX(order_date)   AS last_order
    FROM orders
    GROUP BY customer_id
) o
    ON o.customer_id = c.customer_id
WHERE c.country = 'Australia';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));


PROMPT
PROMPT ---------- Mistake 9: Reading the same table several times ==========
PROMPT >> MISTAKE: three separate reads of orders

EXPLAIN PLAN FOR
SELECT
    (SELECT COUNT(*)
     FROM orders
     WHERE order_date >= DATE '2026-01-01') AS total_orders,
    (SELECT COUNT(*)
     FROM orders
     WHERE order_date >= DATE '2026-01-01'
     AND status = 'CANCELLED') AS cancelled_orders,
    (SELECT SUM(total_amount)
     FROM orders
     WHERE order_date >= DATE '2026-01-01'
     AND status = 'COMPLETED') AS revenue
FROM dual;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> FIX: one pass with CASE

EXPLAIN PLAN FOR
SELECT COUNT(*)                                                  AS total_orders,
       COUNT(CASE WHEN status = 'CANCELLED' THEN 1 END)          AS cancelled_orders,
       SUM(CASE WHEN status = 'COMPLETED' THEN total_amount END) AS revenue
FROM orders
WHERE order_date >= DATE '2026-01-01';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> Both versions return the same numbers:

SELECT
    (SELECT COUNT(*)
     FROM orders
     WHERE order_date >= DATE '2026-01-01') AS total_orders,
    (SELECT COUNT(*)
     FROM orders
     WHERE order_date >= DATE '2026-01-01'
     AND status = 'CANCELLED') AS cancelled_orders,
    (SELECT SUM(total_amount)
     FROM orders
     WHERE order_date >= DATE '2026-01-01'
     AND status = 'COMPLETED') AS revenue
FROM dual;

SELECT COUNT(*)                                                  AS total_orders,
       COUNT(CASE WHEN status = 'CANCELLED' THEN 1 END)          AS cancelled_orders,
       SUM(CASE WHEN status = 'COMPLETED' THEN total_amount END) AS revenue
FROM orders
WHERE order_date >= DATE '2026-01-01';


PROMPT
PROMPT ---------- Mistake 10: DISTINCT hiding a bad join ==========
PROMPT >> MISTAKE: join, then HASH UNIQUE / SORT UNIQUE to remove duplicates

EXPLAIN PLAN FOR
SELECT DISTINCT c.customer_id, c.email
FROM customers c
JOIN orders o
    ON o.customer_id = c.customer_id
JOIN order_lines ol
    ON ol.order_id = o.order_id
WHERE ol.product_id = 42;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> FIX: EXISTS (semi-join)

EXPLAIN PLAN FOR
SELECT c.customer_id, c.email
FROM customers c
WHERE EXISTS (
    SELECT 1
    FROM orders o
    JOIN order_lines ol
        ON ol.order_id = o.order_id
    WHERE o.customer_id = c.customer_id
    AND   ol.product_id = 42
);

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));


PROMPT
PROMPT ---------- Mistake 11: UNION instead of UNION ALL ==========
PROMPT >> MISTAKE: look for SORT UNIQUE / HASH UNIQUE

EXPLAIN PLAN FOR
SELECT order_id, order_date, total_amount
FROM orders
WHERE customer_id = :customer_id
UNION
SELECT order_id, order_date, total_amount
FROM orders_archive
WHERE customer_id = :customer_id;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> FIX: UNION ALL (no de-duplication step)

EXPLAIN PLAN FOR
SELECT order_id, order_date, total_amount
FROM orders
WHERE customer_id = :customer_id
UNION ALL
SELECT order_id, order_date, total_amount
FROM orders_archive
WHERE customer_id = :customer_id;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));


PROMPT
PROMPT ---------- Mistake 12: Paginating in the application ==========
PROMPT >> MISTAKE (wrong results): ROWNUM is applied before ORDER BY,
PROMPT >> so these are 20 arbitrary orders, sorted - not the 20 most recent

SELECT order_id, order_date, total_amount
FROM orders
WHERE customer_id = :customer_id
AND ROWNUM <= 20
ORDER BY order_date DESC;

PROMPT >> Each sample customer only has 10 orders, so the query above returns all of them.
PROMPT >> This shows the problem clearly: "the 5 most recent orders" using ROWNUM...

SELECT order_id, order_date, total_amount
FROM orders
WHERE ROWNUM <= 5
ORDER BY order_date DESC;

PROMPT >> ...and the correct version

SELECT order_id, order_date, total_amount
FROM orders
ORDER BY order_date DESC
FETCH FIRST 5 ROWS ONLY;

PROMPT >> FIX: OFFSET ... FETCH NEXT. Look for a descending index scan and no SORT.

EXPLAIN PLAN FOR
SELECT order_id, order_date, total_amount
FROM orders
WHERE customer_id = :customer_id
ORDER BY order_date DESC
OFFSET :page_offset ROWS FETCH NEXT 20 ROWS ONLY;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

SELECT order_id, order_date, total_amount
FROM orders
WHERE customer_id = :customer_id
ORDER BY order_date DESC
OFFSET :page_offset ROWS FETCH NEXT 20 ROWS ONLY;


PROMPT
PROMPT ############################################################
PROMPT  PART 3: PARSING, STATISTICS AND DESIGN
PROMPT ############################################################

PROMPT
PROMPT ---------- Mistake 13: Literals instead of bind variables ==========
PROMPT >> Simulates an application running 2,000 lookups each way

DECLARE
    l_start PLS_INTEGER;
    l_count NUMBER;
    l_run   VARCHAR2(20) := TO_CHAR(SYSTIMESTAMP, 'HH24MISSFF3');
BEGIN
    -- MISTAKE: a new SQL text (and a hard parse) for every customer.
    -- The run marker in the comment keeps the texts new each time you rerun.
    l_start := DBMS_UTILITY.GET_TIME;
    FOR i IN 1 .. 2000 LOOP
        EXECUTE IMMEDIATE
            'SELECT /* run ' || l_run || ' */ COUNT(*) FROM orders WHERE customer_id = ' || i
            INTO l_count;
    END LOOP;
    test_show_elapsed('Mistake 13 - literals (2,000 hard parses)', l_start);

    -- FIX: one SQL text, parsed once, reused with a bind variable
    l_start := DBMS_UTILITY.GET_TIME;
    FOR i IN 1 .. 2000 LOOP
        EXECUTE IMMEDIATE
            'SELECT /* run ' || l_run || ' */ COUNT(*) FROM orders WHERE customer_id = :customer_id'
            INTO l_count
            USING i;
    END LOOP;
    test_show_elapsed('Mistake 13 - bind variable', l_start);
END;
/

PROMPT >> Statements that differ only by their literals
PROMPT >> (needs SELECT access to V$SQL; skip it if you get ORA-00942)

SELECT force_matching_signature,
       COUNT(*)                     AS versions,
       MAX(SUBSTR(sql_text, 1, 80)) AS example_sql
FROM v$sql
WHERE force_matching_signature > 0
GROUP BY force_matching_signature
HAVING COUNT(*) > 50
ORDER BY versions DESC
FETCH FIRST 10 ROWS ONLY;


PROMPT
PROMPT ---------- Mistake 14: Stale or missing statistics ==========
PROMPT >> MISTAKE: order_import's stats were gathered while it was empty

TRUNCATE TABLE order_import;

INSERT INTO order_import (customer_id, order_date, status, total_amount)
SELECT customer_id, order_date, status, total_amount
FROM external_orders_feed;

COMMIT;

SELECT table_name, num_rows, last_analyzed, stale_stats
FROM user_tab_statistics
WHERE table_name = 'ORDER_IMPORT';

SELECT COUNT(*) AS actual_rows FROM order_import;

PROMPT >> Plan built on "0 rows" (check the Rows column for ORDER_IMPORT)

EXPLAIN PLAN FOR
SELECT c.country, SUM(i.total_amount) AS revenue
FROM order_import i
JOIN customers c
    ON c.customer_id = i.customer_id
GROUP BY c.country;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> FIX: gather stats straight after the load

BEGIN
    DBMS_STATS.GATHER_TABLE_STATS(ownname => USER, tabname => 'ORDER_IMPORT');
END;
/

SELECT table_name, num_rows, last_analyzed, stale_stats
FROM user_tab_statistics
WHERE table_name = 'ORDER_IMPORT';

EXPLAIN PLAN FOR
SELECT c.country, SUM(i.total_amount) AS revenue
FROM order_import i
JOIN customers c
    ON c.customer_id = i.customer_id
GROUP BY c.country;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));


PROMPT
PROMPT ---------- Mistake 15: Unindexed foreign keys ==========
PROMPT >> Foreign keys with no index starting with the same column

SELECT c.table_name, c.constraint_name, cc.column_name
FROM user_constraints c
JOIN user_cons_columns cc
    ON cc.constraint_name = c.constraint_name
WHERE c.constraint_type = 'R'
AND cc.position = 1
AND NOT EXISTS (
    SELECT 1
    FROM user_ind_columns ic
    WHERE ic.table_name      = cc.table_name
    AND   ic.column_name     = cc.column_name
    AND   ic.column_position = 1
)
ORDER BY c.table_name;

PROMPT >> MISTAKE: looking up one order's lines scans all of order_lines

EXPLAIN PLAN FOR
SELECT ol.product_id, ol.quantity, ol.unit_price
FROM order_lines ol
WHERE ol.order_id = :order_id;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'))
;

-- To see the locking problem, use two sessions BEFORE creating the index below.
--   Session 1: update any order line and leave it uncommitted, for example
--              UPDATE order_lines SET quantity = quantity WHERE order_line_id = 1
--   Session 2: insert an order with no lines, then delete it, for example
--              INSERT INTO orders (customer_id, order_date, total_amount) VALUES (1, SYSDATE, 10)
--              DELETE FROM orders WHERE order_id = (SELECT MAX(order_id) FROM orders)
--   The delete in session 2 waits for session 1, because the unindexed foreign key
--   means Oracle needs a lock on the whole order_lines table to check for children.
--   Commit or roll back session 1 and the delete goes through.

PROMPT >> FIX

CREATE INDEX order_lines_order_ix ON order_lines (order_id);

EXPLAIN PLAN FOR
SELECT ol.product_id, ol.quantity, ol.unit_price
FROM order_lines ol
WHERE ol.order_id = :order_id;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));


PROMPT
PROMPT ############################################################
PROMPT  PART 4: ROW-BY-ROW PROCESSING IN PL/SQL
PROMPT  Compare the elapsed times
PROMPT ############################################################

PROMPT
PROMPT ---------- Mistake 16: Looping when one SQL statement would do ==========

DECLARE
    l_start PLS_INTEGER;
BEGIN
    -- MISTAKE
    l_start := DBMS_UTILITY.GET_TIME;
    FOR r IN (
        SELECT customer_id, SUM(total_amount) AS total
        FROM orders
        WHERE status = 'COMPLETED'
        GROUP BY customer_id
    ) LOOP
        UPDATE customers
        SET lifetime_value = r.total
        WHERE customer_id = r.customer_id;
    END LOOP;
    COMMIT;
    test_show_elapsed('Mistake 16 - loop with single-row UPDATEs', l_start);

    -- FIX
    l_start := DBMS_UTILITY.GET_TIME;
    MERGE INTO customers c
    USING (
        SELECT customer_id, SUM(total_amount) AS total
        FROM orders
        WHERE status = 'COMPLETED'
        GROUP BY customer_id
    ) o
        ON (c.customer_id = o.customer_id)
    WHEN MATCHED THEN
        UPDATE SET c.lifetime_value = o.total;
    COMMIT;
    test_show_elapsed('Mistake 16 - one MERGE', l_start);
END;
/


PROMPT
PROMPT ---------- Mistake 17: Fetching rows one at a time ==========

DECLARE
    CURSOR c_orders IS
        SELECT order_id, customer_id, total_amount
        FROM orders
        WHERE order_date >= DATE '2026-01-01';

    r c_orders%ROWTYPE;

    TYPE order_tab IS TABLE OF c_orders%ROWTYPE;
    l_orders order_tab;

    l_start PLS_INTEGER;
BEGIN
    -- MISTAKE: explicit FETCH, one row per fetch
    l_start := DBMS_UTILITY.GET_TIME;
    OPEN c_orders;
    LOOP
        FETCH c_orders INTO r;
        EXIT WHEN c_orders%NOTFOUND;

        process_order(r.order_id, r.customer_id, r.total_amount);
    END LOOP;
    CLOSE c_orders;
    test_show_elapsed('Mistake 17 - FETCH one row at a time', l_start);

    -- FIX: BULK COLLECT with LIMIT
    l_start := DBMS_UTILITY.GET_TIME;
    OPEN c_orders;
    LOOP
        FETCH c_orders BULK COLLECT INTO l_orders LIMIT 1000;
        EXIT WHEN l_orders.COUNT = 0;

        FOR i IN 1 .. l_orders.COUNT LOOP
            process_order(l_orders(i).order_id,
                          l_orders(i).customer_id,
                          l_orders(i).total_amount);
        END LOOP;
    END LOOP;
    CLOSE c_orders;
    test_show_elapsed('Mistake 17 - BULK COLLECT LIMIT 1000', l_start);
END;
/


PROMPT
PROMPT ---------- Mistake 18: Running DML inside a loop ==========

CREATE TYPE order_id_list AS TABLE OF NUMBER;
/

-- MISTAKE version (renamed so both can exist side by side)
CREATE OR REPLACE PROCEDURE archive_orders_loop (p_order_ids IN order_id_list)
IS
BEGIN
    FOR i IN 1 .. p_order_ids.COUNT LOOP
        UPDATE orders
        SET status = 'ARCHIVED'
        WHERE order_id = p_order_ids(i);
    END LOOP;
END;
/

-- FIX version
CREATE OR REPLACE PROCEDURE archive_orders (p_order_ids IN order_id_list)
IS
BEGIN
    FORALL i IN 1 .. p_order_ids.COUNT
        UPDATE orders
        SET status = 'ARCHIVED'
        WHERE order_id = p_order_ids(i);
END;
/

DECLARE
    l_ids   order_id_list;
    l_start PLS_INTEGER;
BEGIN
    SELECT order_id
    BULK COLLECT INTO l_ids
    FROM orders
    WHERE ROWNUM <= 50000;

    l_start := DBMS_UTILITY.GET_TIME;
    archive_orders_loop(l_ids);
    test_show_elapsed('Mistake 18 - UPDATE inside a loop', l_start);
    ROLLBACK;

    l_start := DBMS_UTILITY.GET_TIME;
    archive_orders(l_ids);
    test_show_elapsed('Mistake 18 - FORALL', l_start);
    ROLLBACK;
END;
/


PROMPT
PROMPT ---------- Mistake 19: BULK COLLECT without a LIMIT ==========
PROMPT >> The fix runs first, so the session's peak PGA reading starts clean

DECLARE
    CURSOR c_orders IS
        SELECT order_id, customer_id, total_amount
        FROM orders;

    TYPE order_tab IS TABLE OF c_orders%ROWTYPE;
    l_orders order_tab;
    l_start  PLS_INTEGER;
BEGIN
    -- FIX: memory stays at 1,000 rows
    l_start := DBMS_UTILITY.GET_TIME;
    OPEN c_orders;
    LOOP
        FETCH c_orders BULK COLLECT INTO l_orders LIMIT 1000;
        EXIT WHEN l_orders.COUNT = 0;

        FOR i IN 1 .. l_orders.COUNT LOOP
            process_order(l_orders(i).order_id,
                          l_orders(i).customer_id,
                          l_orders(i).total_amount);
        END LOOP;
    END LOOP;
    CLOSE c_orders;
    test_show_elapsed('Mistake 19 - BULK COLLECT with LIMIT', l_start);
END;
/

PROMPT >> Peak PGA so far (needs access to V$MYSTAT; skip it if you get ORA-00942)

SELECT ROUND(s.value / 1024 / 1024, 1) AS pga_max_mb
FROM v$mystat s
JOIN v$statname n ON n.statistic# = s.statistic#
WHERE n.name = 'session pga memory max';

DECLARE
    TYPE order_tab IS TABLE OF orders%ROWTYPE;
    l_orders order_tab;
    l_start  PLS_INTEGER;
BEGIN
    -- MISTAKE: every row and every column in memory at once
    l_start := DBMS_UTILITY.GET_TIME;
    SELECT *
    BULK COLLECT INTO l_orders
    FROM orders;

    FOR i IN 1 .. l_orders.COUNT LOOP
        process_order(l_orders(i).order_id,
                      l_orders(i).customer_id,
                      l_orders(i).total_amount);
    END LOOP;
    test_show_elapsed('Mistake 19 - BULK COLLECT with no LIMIT', l_start);
    DBMS_OUTPUT.PUT_LINE('Rows held in memory at once: ' || l_orders.COUNT);
END;
/

PROMPT >> Peak PGA after the no-LIMIT version

SELECT ROUND(s.value / 1024 / 1024, 1) AS pga_max_mb
FROM v$mystat s
JOIN v$statname n ON n.statistic# = s.statistic#
WHERE n.name = 'session pga memory max';


PROMPT
PROMPT ---------- Mistake 20: Calling PL/SQL functions from SQL ==========

CREATE OR REPLACE FUNCTION get_customer_tier (p_value IN NUMBER)
RETURN VARCHAR2
IS
BEGIN
    IF p_value >= 10000 THEN
        RETURN 'GOLD';
    ELSIF p_value >= 1000 THEN
        RETURN 'SILVER';
    ELSE
        RETURN 'BRONZE';
    END IF;
END;
/

-- Same function with PRAGMA UDF (renamed so both can exist side by side)
CREATE OR REPLACE FUNCTION get_customer_tier_udf (p_value IN NUMBER)
RETURN VARCHAR2
IS
    PRAGMA UDF;
BEGIN
    IF p_value >= 10000 THEN
        RETURN 'GOLD';
    ELSIF p_value >= 1000 THEN
        RETURN 'SILVER';
    ELSE
        RETURN 'BRONZE';
    END IF;
END;
/

-- Each version runs 10 times, wrapped in a COUNT so nothing is printed.
DECLARE
    l_count NUMBER;
    l_start PLS_INTEGER;
BEGIN
    l_start := DBMS_UTILITY.GET_TIME;
    FOR i IN 1 .. 10 LOOP
        SELECT COUNT(DISTINCT tier) INTO l_count
        FROM (SELECT get_customer_tier(lifetime_value + i) AS tier FROM customers);
    END LOOP;
    test_show_elapsed('Mistake 20 - PL/SQL function per row', l_start);

    l_start := DBMS_UTILITY.GET_TIME;
    FOR i IN 1 .. 10 LOOP
        SELECT COUNT(DISTINCT tier) INTO l_count
        FROM (SELECT get_customer_tier_udf(lifetime_value + i) AS tier FROM customers);
    END LOOP;
    test_show_elapsed('Mistake 20 - function with PRAGMA UDF', l_start);

    l_start := DBMS_UTILITY.GET_TIME;
    FOR i IN 1 .. 10 LOOP
        SELECT COUNT(DISTINCT tier) INTO l_count
        FROM (
            SELECT CASE
                       WHEN lifetime_value + i >= 10000 THEN 'GOLD'
                       WHEN lifetime_value + i >= 1000  THEN 'SILVER'
                       ELSE 'BRONZE'
                   END AS tier
            FROM customers
        );
    END LOOP;
    test_show_elapsed('Mistake 20 - CASE in SQL', l_start);
END;
/


PROMPT
PROMPT ############################################################
PROMPT  PART 5: TRANSACTIONS, ERRORS AND CHECKS
PROMPT ############################################################

PROMPT
PROMPT ---------- Mistake 21: Committing inside a loop ==========
PROMPT >> Saving the current statuses so each version starts from the same data

CREATE TABLE orders_status_backup AS
SELECT order_id, status
FROM orders
WHERE order_date < DATE '2020-01-01'
AND status <> 'ARCHIVED';

SELECT COUNT(*) AS rows_to_archive FROM orders_status_backup;

DECLARE
    l_start PLS_INTEGER;

    PROCEDURE restore_statuses IS
    BEGIN
        MERGE INTO orders o
        USING orders_status_backup b
            ON (o.order_id = b.order_id)
        WHEN MATCHED THEN
            UPDATE SET o.status = b.status;
        COMMIT;
    END;
BEGIN
    -- MISTAKE: one COMMIT per row
    l_start := DBMS_UTILITY.GET_TIME;
    FOR r IN (
        SELECT order_id
        FROM orders
        WHERE order_date < DATE '2020-01-01'
        AND status <> 'ARCHIVED'
    ) LOOP
        UPDATE orders
        SET status = 'ARCHIVED'
        WHERE order_id = r.order_id;

        COMMIT;
    END LOOP;
    test_show_elapsed('Mistake 21 - COMMIT inside the loop', l_start);
    restore_statuses;

    -- FIX: one statement, one COMMIT
    l_start := DBMS_UTILITY.GET_TIME;
    UPDATE orders
    SET status = 'ARCHIVED'
    WHERE order_date < DATE '2020-01-01'
    AND status <> 'ARCHIVED';
    COMMIT;
    test_show_elapsed('Mistake 21 - one UPDATE, one COMMIT', l_start);
    restore_statuses;

    -- FIX for very large changes: restartable batches
    l_start := DBMS_UTILITY.GET_TIME;
    LOOP
        UPDATE orders
        SET status = 'ARCHIVED'
        WHERE order_date < DATE '2020-01-01'
        AND status <> 'ARCHIVED'
        AND ROWNUM <= 50000;

        EXIT WHEN SQL%ROWCOUNT = 0;
        COMMIT;
    END LOOP;
    COMMIT;
    test_show_elapsed('Mistake 21 - batches of 50,000', l_start);
    restore_statuses;
END;
/


PROMPT
PROMPT ---------- Mistake 22: COUNT(*) to check whether a row exists ==========
PROMPT >> MISTAKE: counts every matching row

EXPLAIN PLAN FOR
SELECT COUNT(*)
FROM orders
WHERE customer_id = :customer_id
AND status = 'COMPLETED';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> FIX: ROWNUM = 1 stops at the first match (look for COUNT STOPKEY)

EXPLAIN PLAN FOR
SELECT COUNT(*)
FROM orders
WHERE customer_id = :customer_id
AND status = 'COMPLETED'
AND ROWNUM = 1;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(NULL, NULL, 'BASIC +ROWS +PREDICATE'));

PROMPT >> All three versions in PL/SQL, as in the guide

DECLARE
    p_customer_id NUMBER := :customer_id;
    l_count       NUMBER;
    l_found       NUMBER;
BEGIN
    -- MISTAKE
    SELECT COUNT(*)
    INTO l_count
    FROM orders
    WHERE customer_id = p_customer_id
    AND status = 'COMPLETED';

    IF l_count > 0 THEN
        apply_loyalty_discount(p_customer_id);
    END IF;
    DBMS_OUTPUT.PUT_LINE('COUNT(*) found:   ' || l_count);

    -- FIX
    SELECT COUNT(*)
    INTO l_count
    FROM orders
    WHERE customer_id = p_customer_id
    AND status = 'COMPLETED'
    AND ROWNUM = 1;

    IF l_count > 0 THEN
        apply_loyalty_discount(p_customer_id);
    END IF;
    DBMS_OUTPUT.PUT_LINE('ROWNUM = 1 found: ' || l_count);

    -- FIX (alternative): EXISTS
    SELECT CASE
               WHEN EXISTS (
                   SELECT 1
                   FROM orders
                   WHERE customer_id = p_customer_id
                   AND status = 'COMPLETED'
               ) THEN 1
               ELSE 0
           END
    INTO l_found
    FROM dual;
    DBMS_OUTPUT.PUT_LINE('EXISTS found:     ' || l_found);
END;
/


PROMPT
PROMPT ---------- Mistake 23: Handling errors row by row ==========
PROMPT >> order_import holds the feed from Mistake 14. Some rows have a customer that doesn't exist.

DECLARE
    l_start PLS_INTEGER;
    l_bad   NUMBER;
BEGIN
    -- MISTAKE: one INSERT per row so bad rows can be caught
    l_start := DBMS_UTILITY.GET_TIME;
    FOR r IN (
        SELECT customer_id, order_date, status, total_amount
        FROM order_import
    ) LOOP
        BEGIN
            INSERT INTO orders (customer_id, order_date, status, total_amount)
            VALUES (r.customer_id, r.order_date, r.status, r.total_amount);
        EXCEPTION
            WHEN OTHERS THEN
                log_import_error(r.customer_id, SQLERRM);
        END;
    END LOOP;
    test_show_elapsed('Mistake 23 - row-by-row with EXCEPTION', l_start);

    SELECT COUNT(*) INTO l_bad FROM import_errors;
    DBMS_OUTPUT.PUT_LINE('Errors logged: ' || l_bad);
    ROLLBACK;   -- undo the inserts so the fix starts from the same data
END;
/

PROMPT >> FIX: DML error logging
PROMPT >> skip_unsupported => TRUE is needed because orders has a CLOB column

BEGIN
    DBMS_ERRLOG.CREATE_ERROR_LOG(
        dml_table_name   => 'ORDERS',
        skip_unsupported => TRUE
    );
END;
/

DECLARE
    l_start PLS_INTEGER;
    l_bad   NUMBER;
BEGIN
    l_start := DBMS_UTILITY.GET_TIME;

    INSERT INTO orders (customer_id, order_date, status, total_amount)
    SELECT customer_id, order_date, status, total_amount
    FROM order_import
    LOG ERRORS INTO err$_orders ('Order import') REJECT LIMIT UNLIMITED;

    DBMS_OUTPUT.PUT_LINE('Rows inserted: ' || SQL%ROWCOUNT);
    test_show_elapsed('Mistake 23 - one INSERT with LOG ERRORS', l_start);

    SELECT COUNT(*) INTO l_bad FROM err$_orders WHERE ora_err_tag$ = 'Order import';
    DBMS_OUTPUT.PUT_LINE('Errors logged: ' || l_bad);

    -- Keeps orders unchanged. The ERR$_ORDERS rows stay, because Oracle
    -- writes them in an autonomous transaction.
    ROLLBACK;
END;
/

SELECT ora_err_number$, SUBSTR(ora_err_mesg$, 1, 80) AS error_message, customer_id
FROM err$_orders
WHERE ora_err_tag$ = 'Order import'
FETCH FIRST 5 ROWS ONLY;


PROMPT
PROMPT ############################################################
PROMPT  PART 6: DYNAMIC SQL AND CODE DESIGN
PROMPT ############################################################

PROMPT
PROMPT ---------- Mistake 24: Concatenating values into dynamic SQL ==========

-- MISTAKE version (renamed so both can exist side by side)
CREATE OR REPLACE PROCEDURE get_orders_by_status_concat (
    p_status IN  VARCHAR2,
    p_result OUT SYS_REFCURSOR
)
IS
BEGIN
    OPEN p_result FOR
        'SELECT order_id, order_date, total_amount
         FROM orders
         WHERE status = ''' || p_status || '''';
END;
/

-- FIX version
CREATE OR REPLACE PROCEDURE get_orders_by_status (
    p_status IN  VARCHAR2,
    p_result OUT SYS_REFCURSOR
)
IS
BEGIN
    OPEN p_result FOR
        'SELECT order_id, order_date, total_amount
         FROM orders
         WHERE status = :status'
        USING p_status;
END;
/

PROMPT >> A normal call, then a SQL injection attempt, against each version

DECLARE
    l_cur      SYS_REFCURSOR;
    l_order_id NUMBER;
    l_date     DATE;
    l_amount   NUMBER;
    l_attack   VARCHAR2(100) := q'[X' OR '1'='1]';

    FUNCTION count_rows (p_cur IN OUT SYS_REFCURSOR) RETURN PLS_INTEGER IS
        n PLS_INTEGER := 0;
    BEGIN
        LOOP
            FETCH p_cur INTO l_order_id, l_date, l_amount;
            EXIT WHEN p_cur%NOTFOUND;
            n := n + 1;
        END LOOP;
        CLOSE p_cur;
        RETURN n;
    END;
BEGIN
    get_orders_by_status_concat('CANCELLED', l_cur);
    DBMS_OUTPUT.PUT_LINE('Concatenated, CANCELLED:        ' || count_rows(l_cur) || ' rows');

    get_orders_by_status('CANCELLED', l_cur);
    DBMS_OUTPUT.PUT_LINE('Bind variable, CANCELLED:       ' || count_rows(l_cur) || ' rows');

    get_orders_by_status_concat(l_attack, l_cur);
    DBMS_OUTPUT.PUT_LINE('Concatenated, injection input:  ' || count_rows(l_cur) || ' rows  <-- every order');

    get_orders_by_status(l_attack, l_cur);
    DBMS_OUTPUT.PUT_LINE('Bind variable, injection input: ' || count_rows(l_cur) || ' rows');
END;
/


PROMPT
PROMPT ---------- Mistake 25: Dynamic SQL when static SQL would work ==========

-- MISTAKE version (renamed so both can exist side by side)
CREATE OR REPLACE PROCEDURE set_order_status_dynamic (
    p_order_id IN NUMBER,
    p_status   IN VARCHAR2
)
IS
BEGIN
    EXECUTE IMMEDIATE
        'UPDATE orders SET status = :1 WHERE order_id = :2'
        USING p_status, p_order_id;
END;
/

-- FIX version
CREATE OR REPLACE PROCEDURE set_order_status (
    p_order_id IN orders.order_id%TYPE,
    p_status   IN orders.status%TYPE
)
IS
BEGIN
    UPDATE orders
    SET status = p_status
    WHERE order_id = p_order_id;
END;
/

PROMPT >> Only the static version is recorded as depending on ORDERS

SELECT name, referenced_name, referenced_type
FROM user_dependencies
WHERE name IN ('SET_ORDER_STATUS', 'SET_ORDER_STATUS_DYNAMIC')
AND referenced_type = 'TABLE'
ORDER BY name;

PROMPT >> A typo (statuss) is caught at compile time in static SQL...

CREATE OR REPLACE PROCEDURE set_order_status_typo_test (p_order_id IN NUMBER)
IS
BEGIN
    UPDATE orders SET statuss = 'X' WHERE order_id = p_order_id;
END;
/
SHOW ERRORS

PROMPT >> ...but only when the code runs in dynamic SQL (expect ORA-00904 below)

CREATE OR REPLACE PROCEDURE set_order_status_typo_test (p_order_id IN NUMBER)
IS
BEGIN
    EXECUTE IMMEDIATE 'UPDATE orders SET statuss = :1 WHERE order_id = :2'
        USING 'X', p_order_id;
END;
/
SHOW ERRORS

EXEC set_order_status_typo_test(1);

DROP PROCEDURE set_order_status_typo_test;

PROMPT >> Timing: 20,000 calls each

DECLARE
    l_start PLS_INTEGER;
BEGIN
    l_start := DBMS_UTILITY.GET_TIME;
    FOR i IN 1 .. 20000 LOOP
        set_order_status_dynamic(i, 'COMPLETED');
    END LOOP;
    test_show_elapsed('Mistake 25 - EXECUTE IMMEDIATE', l_start);
    ROLLBACK;

    l_start := DBMS_UTILITY.GET_TIME;
    FOR i IN 1 .. 20000 LOOP
        set_order_status(i, 'COMPLETED');
    END LOOP;
    test_show_elapsed('Mistake 25 - static SQL', l_start);
    ROLLBACK;
END;
/


PROMPT
PROMPT ---------- Mistake 26: Running the same lookup query inside a loop ==========
PROMPT >> Limited to the first 200,000 order lines to keep the run short

DECLARE
    CURSOR c_lines IS
        SELECT order_line_id, product_id, quantity, unit_price
        FROM order_lines
        WHERE order_line_id <= 200000;

    TYPE line_tab IS TABLE OF c_lines%ROWTYPE;
    TYPE category_map IS TABLE OF products.category%TYPE INDEX BY PLS_INTEGER;

    l_lines      line_tab;
    l_category   products.category%TYPE;
    l_categories category_map;
    l_start      PLS_INTEGER;
BEGIN
    -- MISTAKE: a SELECT on products for every line
    l_start := DBMS_UTILITY.GET_TIME;
    OPEN c_lines;
    LOOP
        FETCH c_lines BULK COLLECT INTO l_lines LIMIT 1000;
        EXIT WHEN l_lines.COUNT = 0;

        FOR i IN 1 .. l_lines.COUNT LOOP
            SELECT category
            INTO l_category
            FROM products
            WHERE product_id = l_lines(i).product_id;

            process_line(l_lines(i).order_line_id, l_category);
        END LOOP;
    END LOOP;
    CLOSE c_lines;
    test_show_elapsed('Mistake 26 - lookup query per row', l_start);

    -- FIX: load products into memory once
    l_start := DBMS_UTILITY.GET_TIME;
    FOR p IN (SELECT product_id, category FROM products) LOOP
        l_categories(p.product_id) := p.category;
    END LOOP;

    OPEN c_lines;
    LOOP
        FETCH c_lines BULK COLLECT INTO l_lines LIMIT 1000;
        EXIT WHEN l_lines.COUNT = 0;

        FOR i IN 1 .. l_lines.COUNT LOOP
            process_line(l_lines(i).order_line_id,
                         l_categories(l_lines(i).product_id));
        END LOOP;
    END LOOP;
    CLOSE c_lines;
    test_show_elapsed('Mistake 26 - associative array cache', l_start);
END;
/


PROMPT
PROMPT ---------- Mistake 27: NUMBER for counters and arithmetic ==========

DECLARE
    l_processed NUMBER := 0;
    l_errors    NUMBER := 0;
    l_code      VARCHAR2(20);
    l_start     PLS_INTEGER;
BEGIN
    -- MISTAKE
    l_start := DBMS_UTILITY.GET_TIME;
    FOR i IN 1 .. 10000000 LOOP
        l_processed := l_processed + 1;
    END LOOP;
    test_show_elapsed('Mistake 27 - NUMBER counter (10M loops)', l_start);

    SELECT customer_code
    INTO l_code
    FROM customers
    WHERE customer_id = 1001;
END;
/

DECLARE
    l_processed PLS_INTEGER := 0;
    l_errors    PLS_INTEGER := 0;
    l_code      customers.customer_code%TYPE;
    l_start     PLS_INTEGER;
BEGIN
    -- FIX
    l_start := DBMS_UTILITY.GET_TIME;
    FOR i IN 1 .. 10000000 LOOP
        l_processed := l_processed + 1;
    END LOOP;
    test_show_elapsed('Mistake 27 - PLS_INTEGER counter (10M loops)', l_start);

    SELECT customer_code
    INTO l_code
    FROM customers
    WHERE customer_id = 1001;
END;
/

DECLARE
    l_processed SIMPLE_INTEGER := 0;
    l_start     PLS_INTEGER;
BEGIN
    l_start := DBMS_UTILITY.GET_TIME;
    FOR i IN 1 .. 10000000 LOOP
        l_processed := l_processed + 1;
    END LOOP;
    test_show_elapsed('Mistake 27 - SIMPLE_INTEGER counter (10M loops)', l_start);
END;
/


PROMPT
PROMPT ============================================================
PROMPT  DONE
PROMPT ============================================================
PROMPT To remove everything this script created, run the
PROMPT "drop objects from a previous run" block from the SETUP section.