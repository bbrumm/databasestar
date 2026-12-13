-- Video 371: Why Is My Query Fast in SSMS but Slow in My App?
-- Run "Video 371 - Sample Data.sql" first.
-- Turn on the actual execution plan (Ctrl+M) and tick
-- Query Options > Results > Grid > "Discard results after execution".

USE SalesDemo;
GO

-- =====================================
-- Section 1: The Setup
-- =====================================

-- The Orders table
SELECT TOP (10) *
FROM dbo.Orders;

SELECT COUNT(*) AS TotalOrders
FROM dbo.Orders;

SELECT TOP (5) CustomerID, COUNT(*) AS OrderCount
FROM dbo.Orders
GROUP BY CustomerID
ORDER BY OrderCount DESC;
GO

-- The index (already created by the sample data script)
-- CREATE INDEX IX_Orders_CustomerID ON dbo.Orders (CustomerID);

-- The procedure
CREATE OR ALTER PROCEDURE dbo.GetCustomerOrders
  @CustomerID INT
AS
BEGIN
  SET NOCOUNT ON;

  SELECT OrderID, OrderDate, TotalAmount, Status
  FROM dbo.Orders
  WHERE CustomerID = @CustomerID
  ORDER BY OrderDate;
END;
GO

-- Turn on timing
SET STATISTICS TIME ON;
SET STATISTICS IO ON;
GO

-- Both customers can be fast with their own plan
EXEC sp_recompile 'dbo.GetCustomerOrders';
EXEC dbo.GetCustomerOrders @CustomerID = 42;
GO

EXEC sp_recompile 'dbo.GetCustomerOrders';
EXEC dbo.GetCustomerOrders @CustomerID = 1;
GO

-- =====================================
-- Section 2: Plan Caching
-- =====================================

EXEC dbo.GetCustomerOrders @CustomerID = 42;
EXEC dbo.GetCustomerOrders @CustomerID = 42;
EXEC dbo.GetCustomerOrders @CustomerID = 42;

SELECT cp.usecounts, cp.objtype, st.text
FROM sys.dm_exec_cached_plans cp
CROSS APPLY sys.dm_exec_sql_text(cp.plan_handle) st
WHERE st.objectid = OBJECT_ID('dbo.GetCustomerOrders');
GO

-- =====================================
-- Section 3: Parameter Sniffing
-- =====================================

-- Small customer first: customer 1 reuses the seek plan and spills its sort
EXEC sp_recompile 'dbo.GetCustomerOrders';
EXEC dbo.GetCustomerOrders @CustomerID = 42;
EXEC dbo.GetCustomerOrders @CustomerID = 1;
GO

-- Big customer first: customer 42 reuses the scan plan
EXEC sp_recompile 'dbo.GetCustomerOrders';
EXEC dbo.GetCustomerOrders @CustomerID = 1;
EXEC dbo.GetCustomerOrders @CustomerID = 42;
GO

-- =====================================
-- Section 4: Fast in SSMS, Slow in the App
-- =====================================

-- Step 1: run this in a NEW query window, acting as the app
SET ARITHABORT OFF;

EXEC sp_recompile 'dbo.GetCustomerOrders';
EXEC dbo.GetCustomerOrders @CustomerID = 42;
EXEC dbo.GetCustomerOrders @CustomerID = 1;
GO

-- Step 2: run this in the ORIGINAL SSMS window (ARITHABORT ON)
EXEC dbo.GetCustomerOrders @CustomerID = 1;
GO

-- Step 3: two cached plans, one per set of SET options
SELECT cp.usecounts, pa.value AS set_options, st.text
FROM sys.dm_exec_cached_plans cp
CROSS APPLY sys.dm_exec_sql_text(cp.plan_handle) st
CROSS APPLY sys.dm_exec_plan_attributes(cp.plan_handle) pa
WHERE st.objectid = OBJECT_ID('dbo.GetCustomerOrders')
  AND pa.attribute = 'set_options';
GO

-- =====================================
-- Section 5: How to Spot It
-- =====================================

-- Compare Estimated vs Actual Number of Rows on the Index Seek
EXEC sp_recompile 'dbo.GetCustomerOrders';
EXEC dbo.GetCustomerOrders @CustomerID = 42;
EXEC dbo.GetCustomerOrders @CustomerID = 1;
GO

-- Query Store (on by default for new databases in SQL Server 2022)
ALTER DATABASE SalesDemo
SET QUERY_STORE = ON;
GO

-- =====================================
-- Section 6: Fixes and Trade-offs
-- =====================================

-- Fix 1: OPTION (RECOMPILE)
CREATE OR ALTER PROCEDURE dbo.GetCustomerOrders
  @CustomerID INT
AS
BEGIN
  SET NOCOUNT ON;

  SELECT OrderID, OrderDate, TotalAmount, Status
  FROM dbo.Orders
  WHERE CustomerID = @CustomerID
  ORDER BY OrderDate
  OPTION (RECOMPILE);
END;
GO

EXEC dbo.GetCustomerOrders @CustomerID = 42;
EXEC dbo.GetCustomerOrders @CustomerID = 1;
GO

-- Fix 2: OPTIMIZE FOR UNKNOWN (slide only; plans for the average customer)
CREATE OR ALTER PROCEDURE dbo.GetCustomerOrders
  @CustomerID INT
AS
BEGIN
  SET NOCOUNT ON;

  SELECT OrderID, OrderDate, TotalAmount, Status
  FROM dbo.Orders
  WHERE CustomerID = @CustomerID
  ORDER BY OrderDate
  OPTION (OPTIMIZE FOR (@CustomerID UNKNOWN));
END;
GO

-- Fix 3: Query Store plan forcing
-- Put the original procedure back first
CREATE OR ALTER PROCEDURE dbo.GetCustomerOrders
  @CustomerID INT
AS
BEGIN
  SET NOCOUNT ON;

  SELECT OrderID, OrderDate, TotalAmount, Status
  FROM dbo.Orders
  WHERE CustomerID = @CustomerID
  ORDER BY OrderDate;
END;
GO

-- Force the scan plan in the Query Store report ("Force Plan"), or with:
-- EXEC sp_query_store_force_plan @query_id = <query_id>, @plan_id = <plan_id>;

EXEC sp_recompile 'dbo.GetCustomerOrders';
EXEC dbo.GetCustomerOrders @CustomerID = 42;
EXEC dbo.GetCustomerOrders @CustomerID = 1;
GO

-- Unforce afterwards:
-- EXEC sp_query_store_unforce_plan @query_id = <query_id>, @plan_id = <plan_id>;

-- Fix 4: Parameter Sensitive Plan optimisation (SQL Server 2022)
-- Needs compatibility level 160
-- ALTER DATABASE SalesDemo SET COMPATIBILITY_LEVEL = 160;
