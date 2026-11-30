-- =============================================================================
-- Script Name:   01-retail-cleaning.sql
-- Description:   Cleans and standardizes raw sales data from the staging 
--                table before data visualization.
--                - Trims whitespace and handles nulls in string fields.
--                - Removes duplicate Transaction IDs.
--                - Populates known missing product data.
--                - Corrects abnormal values (negative purchase quantities).
-- Author:        damon bond (damon.g.bond@gmail.com)
-- Created Date:  2026-10-29
-- =============================================================================
SET GLOBAL local_infile = 1;
SET SQL_SAFE_UPDATES = 0;

CREATE TABLE sales_transactions_raw (
Transaction_ID text, Order_ID text, Customer_ID text, Customer_Name text,
Customer_Age text, Customer_Gender text, Customer_Segment text, Order_Date text,
Order_Time text, Sales_Channel text, Store_ID text, Store_Name text,
Country text, Region text, City text, Product_ID text, Product_Name text,
Product_Category text, Product_Subcategory text, Quantity text, Unit_Price text,
Discount_Percentage text, Sales_Amount text, Cost_Amount text, Profit text,
Payment_Method text, Order_Status text, Shipping_Method text, Delivery_Days text,
Return_Flag text, Return_Reason text, Sales_Representative text, Promotion_Code text,
Customer_Rating text, Inventory_Level text, Order_Year text
);
-- =============================================================================
-- Data Setup: Update the file path below to correspond with your local 
-- directory structure before running.
-- =============================================================================
LOAD DATA LOCAL INFILE 'path/to/Sales_transactions_2022_2025.csv'
INTO TABLE sales_transactions_raw
FIELDS TERMINATED BY ',' 
ENCLOSED BY '"'
LINES TERMINATED BY '\r\n'
IGNORE 1 ROWS;

CREATE TABLE sales_transactions_staging1
LIKE sales_transactions_raw;

INSERT sales_transactions_staging1
SELECT *
FROM sales_transactions_raw;

UPDATE sales_transactions_staging1
SET Customer_Age = NULL
WHERE TRIM(Customer_Age) = '';

SELECT *
FROM sales_transactions_staging1
WHERE Customer_Age IS NULL;

UPDATE sales_transactions_staging1
SET Quantity = NULL
WHERE TRIM(Quantity) = '';

UPDATE sales_transactions_staging1
SET Unit_Price = NULL
WHERE TRIM(Unit_Price) = '';

UPDATE sales_transactions_staging1
SET Discount_Percentage = NULL
WHERE TRIM(Discount_Percentage) = '';

UPDATE sales_transactions_staging1
SET Sales_Amount = NULL
WHERE TRIM(Sales_Amount) = '';

UPDATE sales_transactions_staging1
SET Cost_Amount = NULL
WHERE TRIM(Cost_Amount) = '';

UPDATE sales_transactions_staging1
SET Profit = NULL
WHERE TRIM(Profit) = '';

UPDATE sales_transactions_staging1
SET Delivery_Days = NULL
WHERE TRIM(Delivery_Days) = '';

UPDATE sales_transactions_staging1
SET Customer_Rating = NULL
WHERE TRIM(Customer_Rating) = '';

UPDATE sales_transactions_staging1
SET Inventory_Level = NULL
WHERE TRIM(Inventory_Level) = '';

UPDATE sales_transactions_staging1
SET Order_Year = NULL
WHERE TRIM(Order_Year) = '';

UPDATE sales_transactions_staging1
SET Order_Time = NULL
WHERE TRIM(Order_Time) = '';

-- cast columns to proper data types
ALTER TABLE sales_transactions_staging1
MODIFY COLUMN Customer_Age int,
MODIFY COLUMN Quantity int,
MODIFY COLUMN Unit_Price double,
MODIFY COLUMN Discount_Percentage double,
MODIFY COLUMN Sales_Amount double,
MODIFY COLUMN Cost_Amount double,
MODIFY COLUMN Profit double,
MODIFY COLUMN Delivery_Days int,
MODIFY COLUMN Customer_Rating int,
MODIFY COLUMN Inventory_Level int,
MODIFY COLUMN Order_Year int,
MODIFY COLUMN Order_Time time ;

UPDATE sales_transactions_staging1
SET Order_Date = str_to_date(Order_Date, '%m/%d/%Y');

SELECT Order_Date 
FROM sales_transactions_staging1; 

ALTER TABLE sales_transactions_staging1
MODIFY COLUMN Order_Date DATE;

-- standardize the data
-- fix negative purchase quantities to positive
UPDATE sales_transactions_staging1
SET Quantity = ABS(Quantity)
WHERE Quantity < 0;
-- clean up payment methods
SELECT DISTINCT Payment_Method
FROM sales_transactions_staging1;

SELECT Transaction_ID, Order_ID, Payment_Method
FROM sales_transactions_staging1
WHERE Payment_Method = '';

UPDATE sales_transactions_staging1
SET Payment_Method = 'debit card' 
WHERE Payment_Method = 'DebitCard';
       
UPDATE sales_transactions_staging1
SET Payment_Method = TRIM(LOWER(Payment_Method));

UPDATE sales_transactions_staging1
SET Payment_Method = NULL 
WHERE Payment_Method = '';

-- NULL absent data (no return, no promo code, etc.)
UPDATE sales_transactions_staging1
SET Return_Reason = NULL
WHERE Return_Reason = '' AND Return_Flag = 'No'; 

UPDATE sales_transactions_staging1
SET Promotion_Code = NULL
WHERE Promotion_Code = '';

UPDATE sales_transactions_staging1
SET Inventory_Level = NULL
WHERE Inventory_Level = '';

UPDATE sales_transactions_staging1
SET Customer_Name = LOWER(TRIM(Customer_Name));

-- check for badly formatted column categories
SELECT DISTINCT Customer_Gender
FROM sales_transactions_staging1;

UPDATE sales_transactions_staging1
SET Customer_Gender = 'Nonbinary'
WHERE Customer_Gender IN ('Non Binary', 'Non-binary');
UPDATE sales_transactions_staging1
SET Customer_Gender = LOWER(TRIM(Customer_Gender));

UPDATE sales_transactions_staging1
SET Customer_Gender = NULL
WHERE Customer_Gender = '';

UPDATE sales_transactions_staging1
SET City =  TRIM(LOWER(City));

/*SELECT *
FROM sales_transactions_staging1;*/

-- delete duplicate transaction ids
CREATE TABLE sales_transactions_staging2
LIKE sales_transactions_staging1;
INSERT sales_transactions_staging2
SELECT *
FROM sales_transactions_staging1;

ALTER TABLE sales_transactions_staging2 ADD COLUMN temp_id INT AUTO_INCREMENT PRIMARY KEY;

SELECT temp_id 
FROM sales_transactions_staging2
GROUP BY temp_id
HAVING COUNT(Transaction_ID) > 1;

DELETE FROM sales_transactions_staging2
WHERE temp_id IN (
	SELECT temp_id FROM (
		SELECT temp_id FROM sales_transactions_staging2 t1
        WHERE EXISTS (
			SELECT 1 FROM sales_transactions_staging2 t2
            WHERE t2.Transaction_ID = t1.Transaction_ID
				AND t2.temp_id < t1.temp_id -- keep the oldest row/lower id
				)
                LIMIT 1000
			) AS tmp
		);

ALTER TABLE sales_transactions_staging2
DROP COLUMN temp_id;

-- populate blank product name columns with corresponding ids. 
-- query shows count of unique ID rows to be populated (144 blanks to be populated)
SELECT Product_ID, COUNT(Product_ID) AS id_blank_occurences, SUM(COUNT(Product_ID)) OVER(ORDER BY Product_ID) AS rolling_total
FROM sales_transactions_staging2
WHERE Product_Name = ''
GROUP BY Product_ID
ORDER BY Product_ID;

-- checking the product name for a given id (28 unique IDs)
SELECT Product_ID, Product_Name
FROM sales_transactions_staging2
WHERE Product_Name <> ''
GROUP BY Product_ID, Product_Name
ORDER BY Product_ID;
-- create staging table 3 before populating blank product IDs 
CREATE TABLE sales_transactions_staging3
LIKE sales_transactions_staging2;
INSERT sales_transactions_staging3
SELECT *
FROM sales_transactions_staging2;

SET SQL_SAFE_UPDATES = 0;
UPDATE sales_transactions_staging3
SET Product_Name = CASE
	WHEN Product_ID = 'P001' THEN 'AeroBook 14 Laptop'
	WHEN Product_ID = 'P002' THEN 'ProBook 16 Laptop'
	WHEN Product_ID = 'P003' THEN 'EdgeTab 11 Tablet'
    WHEN Product_ID = 'P004' THEN 'Vision 27 Monitor'
    WHEN Product_ID = 'P005' THEN 'Office Keyboard'
    WHEN Product_ID = 'P006' THEN 'Precision Mouse'
    WHEN Product_ID = 'P007' THEN 'NoiseCancel Headset'
    WHEN Product_ID = 'P008' THEN 'SmartDock USB-C'
    WHEN Product_ID = 'P009' THEN 'Office Chair Pro'
    WHEN Product_ID = 'P010' THEN 'Standing Desk'
    WHEN Product_ID = 'P011' THEN 'Meeting Table'
    WHEN Product_ID = 'P012' THEN 'Ergo Footrest'
    WHEN Product_ID = 'P013' THEN 'Desk Lamp'
    WHEN Product_ID = 'P014' THEN 'Filing Cabinet'
    WHEN Product_ID = 'P015' THEN 'Printer Plus'
    WHEN Product_ID = 'P016' THEN 'Laser Toner'
    WHEN Product_ID = 'P017' THEN 'Copy Paper Box'
    WHEN Product_ID = 'P018' THEN 'Premium Pens'
    WHEN Product_ID = 'P019' THEN 'Notebook Pack'
    WHEN Product_ID = 'P020' THEN 'Presentation Kit'
    WHEN Product_ID = 'P021' THEN 'Coffee Machine'
    WHEN Product_ID = 'P022' THEN 'Air Purifier'
    WHEN Product_ID = 'P023' THEN 'Portable Heater'
    WHEN Product_ID = 'P024' THEN 'Desk Fan'
    WHEN Product_ID = 'P025' THEN 'USB Power Hub'
    WHEN Product_ID = 'P026' THEN 'Webcam HD'
    WHEN Product_ID = 'P027' THEN 'Security Camera'
    WHEN Product_ID = 'P028' THEN 'Backup Drive 2TB'
    ELSE Product_Name
END
WHERE Product_Name = '';
-- confirm no blanks
SELECT COUNT(Product_ID)
FROM sales_transactions_staging3
WHERE Product_Name = '';
-- confirm no outlier product names
SELECT DISTINCT Product_ID, Product_Name
FROM sales_transactions_staging3
ORDER BY Product_ID;

ALTER TABLE sales_transactions_staging3 
DROP COLUMN Customer_Age, DROP COLUMN Customer_Gender, DROP COLUMN Store_ID,
DROP COLUMN Store_Name, DROP COLUMN Payment_Method, DROP COLUMN Shipping_Method,
DROP COLUMN Delivery_Days, DROP COLUMN Sales_Representative;

SELECT * FROM sales_transactions_staging3
LIMIT 1000;
