-- SmartShop Inventory System: Complex SQL Queries (Joins, Subqueries, Aggregations)
-- Assumed schema additions beyond simple_queries.sql:
--   Products(ProductID, ProductName, CategoryID, SupplierID, Price)
--   Suppliers(SupplierID, SupplierName)
--   Sales(SaleID, ProductID, StoreID, SaleDate, UnitsSold)
--   Stores(StoreID, StoreLocation)
--   Inventory(ProductID, StoreID, StockLevel)
--   Deliveries(DeliveryID, SupplierID, ProductID, StoreID, ExpectedDate, DeliveryDate, UnitsDelivered)
-- Parameters use :param syntax (bind variables).

/* =========================================================
   1) Multi-table JOINs
   Track product sales by date and store
   ========================================================= */
-- Join Products, Sales, Stores for StoreLocation
-- Optimization: drop unnecessary Suppliers join to avoid row loss and extra work.
SELECT p.ProductName,
       s.SaleDate,
       st.StoreLocation,
       s.UnitsSold
FROM Sales s
JOIN Products p ON p.ProductID = s.ProductID
JOIN Stores st  ON st.StoreID  = s.StoreID
WHERE s.SaleDate BETWEEN :start_date AND :end_date
ORDER BY s.SaleDate ASC, p.ProductName ASC, st.StoreLocation ASC;

-- Daily rollup of sales by product and store (trend)
-- Note: If your DB requires date casting, replace the DATE() call accordingly.
--   PostgreSQL: CAST(s.SaleDate AS date) or s.SaleDate::date
--   SQL Server: CAST(s.SaleDate AS date)
--   MySQL: DATE(s.SaleDate)
SELECT p.ProductName,
       DATE(s.SaleDate) AS SaleDay,
       st.StoreLocation,
       SUM(s.UnitsSold) AS UnitsSold
FROM Sales s
JOIN Products p  ON p.ProductID = s.ProductID
JOIN Stores st   ON st.StoreID  = s.StoreID
WHERE s.SaleDate BETWEEN :start_date AND :end_date
GROUP BY p.ProductID, p.ProductName, DATE(s.SaleDate), st.StoreLocation
ORDER BY SaleDay ASC, p.ProductName ASC, st.StoreLocation ASC;

/* =========================================================
   2) Subqueries (nested) and Aggregations
   ========================================================= */
-- Total sales for each product (optimized: pre-aggregate with LEFT JOIN instead of correlated subquery)
SELECT p.ProductID,
       p.ProductName,
       COALESCE(sales.TotalUnitsSold, 0) AS TotalUnitsSold
FROM Products p
LEFT JOIN (
  SELECT s.ProductID, SUM(s.UnitsSold) AS TotalUnitsSold
  FROM Sales s
  WHERE s.SaleDate BETWEEN :start_date AND :end_date
  GROUP BY s.ProductID
) sales ON sales.ProductID = p.ProductID
ORDER BY TotalUnitsSold DESC, p.ProductName ASC;

-- Alternative (slower on large datasets) using correlated subquery, kept for reference
-- SELECT p.ProductID,
--        p.ProductName,
--        COALESCE((SELECT SUM(s.UnitsSold)
--                  FROM Sales s
--                  WHERE s.ProductID = p.ProductID
--                    AND s.SaleDate BETWEEN :start_date AND :end_date), 0) AS TotalUnitsSold
-- FROM Products p
-- ORDER BY TotalUnitsSold DESC, p.ProductName ASC;

-- Identify suppliers with the most delayed deliveries
-- "Delayed" means DeliveryDate > ExpectedDate. Compute the flag once, then aggregate.
SELECT sup.SupplierID,
       sup.SupplierName,
       COUNT(*) AS TotalDeliveries,
       SUM(df.IsDelayed) AS DelayedDeliveries,
       100.0 * SUM(df.IsDelayed) / COUNT(*) AS DelayRatePercent
       -- Average delay days (DB-specific):
       --   PostgreSQL example: AVG(GREATEST(0, EXTRACT(DAY FROM (d.DeliveryDate - d.ExpectedDate)))) AS AvgDelayDays
       --   SQL Server example: AVG(GREATEST(0, DATEDIFF(day, d.ExpectedDate, d.DeliveryDate))) AS AvgDelayDays
       --   MySQL example:      AVG(GREATEST(0, DATEDIFF(d.DeliveryDate, d.ExpectedDate))) AS AvgDelayDays
FROM (
  SELECT d.SupplierID,
         CASE WHEN d.DeliveryDate > d.ExpectedDate THEN 1 ELSE 0 END AS IsDelayed
  FROM Deliveries d
  WHERE d.ExpectedDate BETWEEN :start_date AND :end_date
) df
JOIN Suppliers sup ON sup.SupplierID = df.SupplierID
GROUP BY sup.SupplierID, sup.SupplierName
ORDER BY DelayedDeliveries DESC, DelayRatePercent DESC;

-- Supplier performance summary (delivered stock + on-time rate)
SELECT sup.SupplierID,
       sup.SupplierName,
       COALESCE(SUM(d.UnitsDelivered), 0) AS UnitsDelivered,
       AVG(CASE WHEN d.DeliveryDate <= d.ExpectedDate THEN 1.0 ELSE 0.0 END) AS OnTimeRate
FROM Deliveries d
JOIN Suppliers sup ON sup.SupplierID = d.SupplierID
WHERE d.DeliveryDate BETWEEN :start_date AND :end_date
GROUP BY sup.SupplierID, sup.SupplierName
ORDER BY UnitsDelivered DESC, OnTimeRate DESC;

/* =========================================================
   3) Consolidated inventory across stores
   ========================================================= */
-- Consolidated stock per product across all stores (group by stable key to avoid name collisions)
SELECT p.ProductName,
       COALESCE(SUM(i.StockLevel), 0) AS TotalStock,
       AVG(i.StockLevel) AS AvgStockPerStore,
       MIN(i.StockLevel) AS MinStockPerStore,
       MAX(i.StockLevel) AS MaxStockPerStore
FROM Products p
LEFT JOIN Inventory i ON i.ProductID = p.ProductID
GROUP BY p.ProductID, p.ProductName
ORDER BY p.ProductName ASC;

-- Inventory by product and store (detail view)
SELECT p.ProductName,
       st.StoreLocation,
       i.StockLevel
FROM Inventory i
JOIN Products p ON p.ProductID = i.ProductID
JOIN Stores   st ON st.StoreID  = i.StoreID
ORDER BY p.ProductName ASC, st.StoreLocation ASC;

/* =========================================================
   4) Index recommendations and tuning notes
   ========================================================= */
-- Create indexes on high-selectivity, frequently filtered/joined columns.
-- Adjust syntax per RDBMS (PostgreSQL/MySQL/SQL Server). Evaluate with EXPLAIN before/after.
-- Sales: accelerate date-bound queries by product/store
CREATE INDEX IF NOT EXISTS idx_sales_product_date ON Sales(ProductID, SaleDate);
CREATE INDEX IF NOT EXISTS idx_sales_store_date   ON Sales(StoreID,  SaleDate);
-- Optionally include UnitsSold in covering indexes (vendor-specific INCLUDE/INCLUDE COLUMNS).

-- Deliveries: performance for supplier delay analyses
CREATE INDEX IF NOT EXISTS idx_deliveries_supplier_expected ON Deliveries(SupplierID, ExpectedDate);
CREATE INDEX IF NOT EXISTS idx_deliveries_supplier_delivery ON Deliveries(SupplierID, DeliveryDate);

-- Inventory: consolidate by product and per-store lookups
CREATE INDEX IF NOT EXISTS idx_inventory_product_store ON Inventory(ProductID, StoreID);

-- Products: joins to Suppliers
CREATE INDEX IF NOT EXISTS idx_products_supplier ON Products(SupplierID);

-- General query structuring tips applied above:
--  - Removed unnecessary joins (Suppliers) from sales detail query.
--  - Replaced correlated subquery with pre-aggregated LEFT JOIN.
--  - Grouped by stable keys (ProductID, SupplierID) to avoid name-collision mismatches.
--  - Computed expensive CASE once via subquery before aggregation to reduce repeated work.
