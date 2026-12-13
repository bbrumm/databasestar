-- Video 371: SalesDemo setup
CREATE DATABASE SalesDemo;
GO
USE SalesDemo;
GO

ALTER DATABASE SalesDemo SET QUERY_STORE = ON (QUERY_CAPTURE_MODE = ALL);
GO

CREATE TABLE dbo.Orders (
  OrderID INT IDENTITY(1,1) PRIMARY KEY,
  CustomerID INT NOT NULL,
  OrderDate DATETIME2 NOT NULL,
  TotalAmount DECIMAL(10,2) NOT NULL,
  Status VARCHAR(20) NOT NULL
);
GO

-- 200,000 typical customers (IDs 2 to 200001) with 10 orders each
WITH nums AS (
  SELECT TOP (2000000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n
  FROM sys.all_objects a
  CROSS JOIN sys.all_objects b
)
INSERT INTO dbo.Orders (CustomerID, OrderDate, TotalAmount, Status)
SELECT ((n - 1) % 200000) + 2,
  DATEADD(MINUTE, -CAST(n AS INT), '2026-12-01'),
  CAST((n % 500) + 10 AS DECIMAL(10,2)),
  CASE n % 3 WHEN 0 THEN 'Shipped' WHEN 1 THEN 'Pending' ELSE 'Delivered' END
FROM nums;
GO

-- 1 wholesale customer (ID 1) with 50,000 orders
WITH nums AS (
  SELECT TOP (50000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n
  FROM sys.all_objects a
  CROSS JOIN sys.all_objects b
)
INSERT INTO dbo.Orders (CustomerID, OrderDate, TotalAmount, Status)
SELECT 1,
  DATEADD(MINUTE, -CAST(n * 7 AS INT), '2026-12-01'),
  CAST((n % 2000) + 50 AS DECIMAL(10,2)),
  CASE n % 3 WHEN 0 THEN 'Shipped' WHEN 1 THEN 'Pending' ELSE 'Delivered' END
FROM nums;
GO

CREATE INDEX IX_Orders_CustomerID ON dbo.Orders (CustomerID);
GO
