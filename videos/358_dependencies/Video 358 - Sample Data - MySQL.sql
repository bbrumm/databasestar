-- Video 358: Your Table Change Will Break Something You Can't See
-- Sample data for MySQL 8.0
--
-- Creates the video358 database, with:
--   tables:     customer, orders, customer_audit
--   view:       vw_customer_orders           (uses customer.email)
--   procedure:  get_customer_by_email        (uses customer.email)
--   function:   customer_full_name           (uses first_name and last_name only)
--   trigger:    trg_customer_email_audit     (uses email through OLD and NEW)
--   procedure:  export_customer_emails       (dynamic SQL, for the "what the catalog misses" demo)
--
-- Run the whole script. It drops and recreates the database, so you can run it again
-- to reset everything after the DROP COLUMN demo.
-- The DELIMITER lines work in the mysql client, MySQL Workbench and DataGrip.

DROP DATABASE IF EXISTS video358;
CREATE DATABASE video358;
USE video358;

-- =====================================================================
-- Tables
-- =====================================================================

CREATE TABLE customer (
    customer_id INT          NOT NULL AUTO_INCREMENT,
    first_name  VARCHAR(50)  NOT NULL,
    last_name   VARCHAR(50)  NOT NULL,
    email       VARCHAR(200),
    created_at  DATE         NOT NULL DEFAULT (CURRENT_DATE),
    CONSTRAINT pk_customer PRIMARY KEY (customer_id)
);

CREATE TABLE orders (
    order_id     INT           NOT NULL AUTO_INCREMENT,
    customer_id  INT           NOT NULL,
    order_date   DATE          NOT NULL,
    total_amount DECIMAL(10,2) NOT NULL,
    CONSTRAINT pk_orders PRIMARY KEY (order_id),
    CONSTRAINT fk_orders_customer FOREIGN KEY (customer_id)
        REFERENCES customer (customer_id)
);

CREATE TABLE customer_audit (
    audit_id    INT          NOT NULL AUTO_INCREMENT,
    customer_id INT          NOT NULL,
    old_email   VARCHAR(200),
    new_email   VARCHAR(200),
    changed_at  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_customer_audit PRIMARY KEY (audit_id)
);

-- =====================================================================
-- Data: 10 customers, 20 orders
-- =====================================================================

INSERT INTO customer (first_name, last_name, email, created_at) VALUES
('Olivia',  'Chen',     'olivia.chen@example.com',     '2025-01-14'),
('Liam',    'Patel',    'liam.patel@example.com',      '2025-02-03'),
('Amelia',  'Nguyen',   'amelia.nguyen@example.com',   '2025-02-27'),
('Noah',    'Williams', 'noah.williams@example.com',   '2025-03-19'),
('Isla',    'Brown',    'isla.brown@example.com',      '2025-04-08'),
('Jack',    'Singh',    'jack.singh@example.com',      '2025-05-22'),
('Mia',     'Taylor',   'mia.taylor@example.com',      '2025-06-30'),
('Oliver',  'Kim',      'oliver.kim@example.com',      '2025-08-11'),
('Grace',   'Wilson',   'grace.wilson@example.com',    '2025-09-05'),
('Leo',     'Martin',   'leo.martin@example.com',      '2025-10-17');

INSERT INTO orders (customer_id, order_date, total_amount) VALUES
(1, '2026-01-05',  89.95),
(1, '2026-03-12', 145.00),
(2, '2026-01-20',  32.50),
(3, '2026-02-02', 210.75),
(3, '2026-04-18',  64.20),
(3, '2026-06-09',  18.99),
(4, '2026-02-14', 120.00),
(5, '2026-03-01',  55.40),
(5, '2026-05-23',  99.99),
(6, '2026-03-30', 310.00),
(6, '2026-07-04',  42.10),
(7, '2026-04-11',  76.85),
(7, '2026-08-19', 154.30),
(7, '2026-09-27',  23.45),
(8, '2026-05-06', 199.00),
(8, '2026-10-02',  61.75),
(9, '2026-06-15',  88.00),
(9, '2026-09-08', 132.60),
(10, '2026-07-21',  47.25),
(10, '2026-10-29', 275.90);

-- =====================================================================
-- Objects that depend on customer
-- =====================================================================

-- View: each customer with their orders. Uses the email column.
CREATE VIEW vw_customer_orders AS
SELECT c.customer_id,
       c.first_name,
       c.last_name,
       c.email,
       o.order_id,
       o.order_date,
       o.total_amount
FROM customer c
JOIN orders o
  ON o.customer_id = c.customer_id;

DELIMITER //

-- Procedure: look up a customer by email. Uses the email column.
-- Usage: CALL get_customer_by_email('olivia.chen@example.com');
CREATE PROCEDURE get_customer_by_email(IN p_email VARCHAR(200))
BEGIN
    SELECT customer_id, first_name, last_name, email
    FROM customer
    WHERE email = p_email;
END //

-- Function: a customer's full name. Uses first_name and last_name, not email.
-- Usage: SELECT customer_full_name(1);
CREATE FUNCTION customer_full_name(p_customer_id INT)
RETURNS VARCHAR(101)
READS SQL DATA
BEGIN
    DECLARE v_full_name VARCHAR(101);

    SELECT CONCAT(first_name, ' ', last_name)
    INTO v_full_name
    FROM customer
    WHERE customer_id = p_customer_id;

    RETURN v_full_name;
END //

-- Trigger: write to customer_audit when a customer's email changes.
CREATE TRIGGER trg_customer_email_audit
AFTER UPDATE ON customer
FOR EACH ROW
BEGIN
    IF NOT (NEW.email <=> OLD.email) THEN
        INSERT INTO customer_audit (customer_id, old_email, new_email)
        VALUES (NEW.customer_id, OLD.email, NEW.email);
    END IF;
END //

-- Procedure with dynamic SQL: the query is built as a string.
-- Usage: CALL export_customer_emails();
CREATE PROCEDURE export_customer_emails()
BEGIN
    SET @v_sql = 'SELECT email FROM customer';
    PREPARE stmt FROM @v_sql;
    EXECUTE stmt;
    DEALLOCATE PREPARE stmt;
END //

DELIMITER ;
