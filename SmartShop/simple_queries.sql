-- SmartShop Inventory System: Simple SQL Queries
-- Assumed schema:
--   Products(ProductID, ProductName, CategoryID, Price, StockLevel)
--   Categories(CategoryID, CategoryName)
-- If Category is stored directly on Products, replace c.CategoryName with p.Category and drop the JOIN.

-- 1) Retrieve product details
SELECT p.ProductName, c.CategoryName AS Category, p.Price, p.StockLevel
FROM Products p
JOIN Categories c ON c.CategoryID = p.CategoryID;

-- 2) Products in a specific category (by category name)
--   Bind :category_name (e.g., 'Beverages')
SELECT p.ProductName, c.CategoryName AS Category, p.Price, p.StockLevel
FROM Products p
JOIN Categories c ON c.CategoryID = p.CategoryID
WHERE c.CategoryName = :category_name;

--    (alternative by CategoryID)
--   Bind :category_id (e.g., 3)
SELECT p.ProductName, c.CategoryName AS Category, p.Price, p.StockLevel
FROM Products p
JOIN Categories c ON c.CategoryID = p.CategoryID
WHERE p.CategoryID = :category_id;

-- 3) Products with low stock levels
--   Bind :threshold (e.g., 10)
SELECT p.ProductName, c.CategoryName AS Category, p.Price, p.StockLevel
FROM Products p
JOIN Categories c ON c.CategoryID = p.CategoryID
WHERE p.StockLevel <= :threshold;

-- 4) Sort by Price ascending (no filters)
SELECT p.ProductName, c.CategoryName AS Category, p.Price, p.StockLevel
FROM Products p
JOIN Categories c ON c.CategoryID = p.CategoryID
ORDER BY p.Price ASC;

-- 5) Combined filter (category + low stock) and sort by Price ascending
--   Bind :category_name and :threshold
SELECT p.ProductName, c.CategoryName AS Category, p.Price, p.StockLevel
FROM Products p
JOIN Categories c ON c.CategoryID = p.CategoryID
WHERE c.CategoryName = :category_name
  AND p.StockLevel <= :threshold
ORDER BY p.Price ASC;

