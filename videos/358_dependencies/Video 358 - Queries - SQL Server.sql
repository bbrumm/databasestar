-- Video 358: Your Table Change Will Break Something You Can't See
-- Demo queries for SQL Server, in the order they appear in the script.
-- Run "Video 358 - Sample Data - SQL Server.sql" first.

USE video358;
GO

-- =====================================================================
-- Hook: the change that breaks things
-- Only run this on a copy, or run the sample data script again afterwards.
-- =====================================================================

-- ALTER TABLE dbo.customer DROP COLUMN email;

-- =====================================================================
-- Section 1: The sample database
-- =====================================================================

SELECT * FROM customer;

SELECT * FROM orders;

-- Optional: show each dependent object working before we look for them
SELECT * FROM dbo.vw_customer_orders;
EXEC dbo.get_customer_by_email @email = N'olivia.chen@example.com';
SELECT dbo.customer_full_name(1) AS full_name;
EXEC dbo.export_customer_emails;

-- =====================================================================
-- Section 3: SQL Server
-- =====================================================================

-- Views, procedures, functions and triggers that reference the table
SELECT r.referencing_schema_name,
       r.referencing_entity_name,
       o.type_desc
FROM sys.dm_sql_referencing_entities('dbo.customer', 'OBJECT') r
JOIN sys.objects o
  ON o.object_id = r.referencing_id;

-- Which of those objects use the email column
SELECT r.referencing_schema_name,
       r.referencing_entity_name
FROM sys.dm_sql_referencing_entities('dbo.customer', 'OBJECT') r
CROSS APPLY sys.dm_sql_referenced_entities(
    QUOTENAME(r.referencing_schema_name) + '.' + QUOTENAME(r.referencing_entity_name),
    'OBJECT') c
WHERE c.referenced_entity_name = 'customer'
  AND c.referenced_minor_name = 'email';

-- Foreign keys that point to customer
SELECT fk.name AS fk_name,
       OBJECT_SCHEMA_NAME(fk.parent_object_id) AS schema_name,
       OBJECT_NAME(fk.parent_object_id) AS referencing_table
FROM sys.foreign_keys fk
WHERE fk.referenced_object_id = OBJECT_ID('dbo.customer');

-- Every trigger on customer
SELECT name, is_disabled
FROM sys.triggers
WHERE parent_id = OBJECT_ID('dbo.customer');

-- What SQL Server misses: the dynamic SQL procedure
-- Show its definition, then run the first query in this section again
-- and point out that export_customer_emails isn't in the list.
EXEC sp_helptext 'dbo.export_customer_emails';

-- Search the code of every object for the table name
SELECT OBJECT_SCHEMA_NAME(m.object_id) AS schema_name,
       OBJECT_NAME(m.object_id) AS object_name
FROM sys.sql_modules m
WHERE m.definition LIKE '%customer%';

-- =====================================================================
-- Section 6 (optional): recent queries from Query Store
-- Query Store is on by default for new databases in SQL Server 2022.
-- On older versions: ALTER DATABASE video358 SET QUERY_STORE = ON;
-- =====================================================================

SELECT TOP 20
       qt.query_sql_text,
       MAX(rs.last_execution_time) AS last_run
FROM sys.query_store_query_text qt
JOIN sys.query_store_query q
  ON q.query_text_id = qt.query_text_id
JOIN sys.query_store_plan p
  ON p.query_id = q.query_id
JOIN sys.query_store_runtime_stats rs
  ON rs.plan_id = p.plan_id
WHERE qt.query_sql_text LIKE '%customer%'
GROUP BY qt.query_sql_text
ORDER BY last_run DESC;
