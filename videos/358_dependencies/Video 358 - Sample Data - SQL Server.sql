-- Video 358: Your Table Change Will Break Something You Can't See
-- Sample data for SQL Server (2016 or later)
--
-- Creates the video358 database, with these objects in the dbo schema:
--   tables:     customer, orders, customer_audit
--   view:       vw_customer_orders           (uses customer.email)
--   procedure:  get_customer_by_email        (uses customer.email)
--   function:   customer_full_name           (uses first_name and last_name only)
--   trigger:    trg_customer_email_audit     (uses email through inserted and deleted)
--   procedure:  export_customer_emails       (dynamic SQL, for the "what the catalog misses" demo)
--
-- Run the whole script. It drops and recreates the objects, so you can run it again
-- to reset everything after any DROP COLUMN test.
-- The GO lines work in SSMS, Azure Data Studio and DataGrip.

IF DB_ID('video358') IS NULL
    CREATE DATABASE video358;
GO

USE video358;
GO

DROP PROCEDURE IF EXISTS dbo.export_customer_emails;
DROP PROCEDURE IF EXISTS dbo.get_customer_by_email;
DROP FUNCTION IF EXISTS dbo.customer_full_name;
DROP VIEW IF EXISTS dbo.vw_customer_orders;
DROP TABLE IF EXISTS dbo.customer_audit;
DROP TABLE IF EXISTS dbo.orders;
DROP TABLE IF EXISTS dbo.customer;
GO

-- =====================================================================
-- Tables
-- =====================================================================

CREATE TABLE dbo.customer (
    customer_id INT IDENTITY(1,1) NOT NULL,
    first_name  NVARCHAR(50)  NOT NULL,
    last_name   NVARCHAR(50)  NOT NULL,
    email       NVARCHAR(200) NULL,
    created_at  DATE          NOT NULL CONSTRAINT df_customer_created_at DEFAULT (CAST(GETDATE() AS DATE)),
    CONSTRAINT pk_customer PRIMARY KEY (customer_id)
);

CREATE TABLE dbo.orders (
    order_id     INT IDENTITY(1,1) NOT NULL,
    customer_id  INT           NOT NULL,
    order_date   DATE          NOT NULL,
    total_amount DECIMAL(10,2) NOT NULL,
    CONSTRAINT pk_orders PRIMARY KEY (order_id),
    CONSTRAINT fk_orders_customer FOREIGN KEY (customer_id)
        REFERENCES dbo.customer (customer_id)
);

CREATE TABLE dbo.customer_audit (
    audit_id    INT IDENTITY(1,1) NOT NULL,
    customer_id INT           NOT NULL,
    old_email   NVARCHAR(200) NULL,
    new_email   NVARCHAR(200) NULL,
    changed_at  DATETIME2     NOT NULL CONSTRAINT df_customer_audit_changed_at DEFAULT (SYSDATETIME()),
    CONSTRAINT pk_customer_audit PRIMARY KEY (audit_id)
);
GO

-- =====================================================================
-- Data: 10 customers, 20 orders
-- =====================================================================

INSERT INTO dbo.customer (first_name, last_name, email, created_at) VALUES
(N'Olivia',  N'Chen',     N'olivia.chen@example.com',     '2025-01-14'),
(N'Liam',    N'Patel',    N'liam.patel@example.com',      '2025-02-03'),
(N'Amelia',  N'Nguyen',   N'amelia.nguyen@example.com',   '2025-02-27'),
(N'Noah',    N'Williams', N'noah.williams@example.com',   '2025-03-19'),
(N'Isla',    N'Brown',    N'isla.brown@example.com',      '2025-04-08'),
(N'Jack',    N'Singh',    N'jack.singh@example.com',      '2025-05-22'),
(N'Mia',     N'Taylor',   N'mia.taylor@example.com',      '2025-06-30'),
(N'Oliver',  N'Kim',      N'oliver.kim@example.com',      '2025-08-11'),
(N'Grace',   N'Wilson',   N'grace.wilson@example.com',    '2025-09-05'),
(N'Leo',     N'Martin',   N'leo.martin@example.com',      '2025-10-17');

INSERT INTO dbo.orders (customer_id, order_date, total_amount) VALUES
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
GO

-- =====================================================================
-- Objects that depend on customer
-- =====================================================================

-- View: each customer with their orders. Uses the email column.
CREATE VIEW dbo.vw_customer_orders
AS
SELECT c.customer_id,
       c.first_name,
       c.last_name,
       c.email,
       o.order_id,
       o.order_date,
       o.total_amount
FROM dbo.customer c
JOIN dbo.orders o
  ON o.customer_id = c.customer_id;
GO

-- Procedure: look up a customer by email. Uses the email column.
-- Usage: EXEC dbo.get_customer_by_email @email = N'olivia.chen@example.com';
CREATE PROCEDURE dbo.get_customer_by_email
    @email NVARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT customer_id, first_name, last_name, email
    FROM dbo.customer
    WHERE email = @email;
END;
GO

-- Function: a customer's full name. Uses first_name and last_name, not email.
-- Usage: SELECT dbo.customer_full_name(1);
CREATE FUNCTION dbo.customer_full_name (@customer_id INT)
RETURNS NVARCHAR(101)
AS
BEGIN
    DECLARE @full_name NVARCHAR(101);

    SELECT @full_name = first_name + N' ' + last_name
    FROM dbo.customer
    WHERE customer_id = @customer_id;

    RETURN @full_name;
END;
GO

-- Trigger: write to customer_audit when a customer's email changes.
-- The trigger reads email from the inserted and deleted pseudo-tables,
-- which SQL Server may not record as a reference to dbo.customer.email.
CREATE TRIGGER dbo.trg_customer_email_audit
ON dbo.customer
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF UPDATE(email)
    BEGIN
        INSERT INTO dbo.customer_audit (customer_id, old_email, new_email)
        SELECT i.customer_id, d.email, i.email
        FROM inserted i
        JOIN deleted d
          ON d.customer_id = i.customer_id
        WHERE ISNULL(d.email, N'') <> ISNULL(i.email, N'');
    END;
END;
GO

-- Procedure with dynamic SQL: the query is built as a string.
-- Usage: EXEC dbo.export_customer_emails;
CREATE PROCEDURE dbo.export_customer_emails
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @sql NVARCHAR(MAX) = N'SELECT email FROM dbo.customer;';
    EXEC sp_executesql @sql;
END;
GO
