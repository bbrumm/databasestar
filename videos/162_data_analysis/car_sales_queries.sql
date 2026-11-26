/*
Queries on the car sales database
*/

/* 01 */
SELECT *
FROM car_prices;

/* 02 */
SELECT
state,
COUNT(*)
FROM car_prices
GROUP BY state;

/* 03 */
SELECT *
FROM car_prices
WHERE state = '3vwd17aj3fm276741';

/* 04 */
SELECT *
FROM car_prices
WHERE LENGTH(state) > 2;

/* 05 */
SELECT *
FROM car_prices
WHERE body = 'Navitgation';

/* 06 */
CREATE TEMPORARY TABLE car_prices_valid AS
SELECT *
FROM car_prices
WHERE body != 'Navitgation';

/* 07 */
SELECT
state,
COUNT(*)
FROM car_prices_valid
GROUP BY state;

/* 08 */
SELECT
make,
model,
COUNT(*)
FROM car_prices_valid
GROUP BY make, model
ORDER BY COUNT(*) DESC;

/* 09 */
SELECT *
FROM car_prices_valid
WHERE make = '';

/* 10 */

DROP TABLE car_prices_valid;

CREATE TEMPORARY TABLE car_prices_valid AS
SELECT *
FROM car_prices
WHERE body != 'Navitgation'
AND make != '';

/* 11 */

SELECT
state,
AVG(sellingprice) AS avg_sale_price
FROM car_prices_valid
GROUP BY state
ORDER BY AVG(sellingprice) ASC;

/* 12 */

SELECT *
FROM car_prices_valid;

/* 13 */

SELECT saledate
FROM car_prices_valid
LIMIT 1000;

/* 14 */

SELECT saledate,
MID(saledate, 12, 4) AS sale_year
FROM car_prices_valid
LIMIT 1000;


/* 15 */

SELECT saledate,
MID(saledate, 12, 4) AS sale_year,
MID(saledate, 5, 3) AS sale_monthname
FROM car_prices_valid
LIMIT 1000;

/* 16 */
SELECT saledate,
MID(saledate, 12, 4) AS sale_year,
MID(saledate, 5, 3) AS sale_monthname,
MID(saledate, 9, 2) AS sale_day
FROM car_prices_valid
LIMIT 1000;

/* 17 */
SELECT saledate,
MID(saledate, 12, 4) AS sale_year,
MID(saledate, 5, 3) AS sale_monthname,
MID(saledate, 9, 2) AS sale_day,
CASE MID(saledate, 5, 3) 
	WHEN 'Jan' THEN 1
    WHEN 'Feb' THEN 2
    WHEN 'Mar' THEN 3
    WHEN 'Apr' THEN 4
    WHEN 'May' THEN 5
    WHEN 'Jun' THEN 6
    WHEN 'Jul' THEN 7
    WHEN 'Aug' THEN 8
    WHEN 'Sep' THEN 9
    WHEN 'Oct' THEN 10
    WHEN 'Nov' THEN 11
    WHEN 'Dec' THEN 12
    ELSE 'None'
END AS sale_month
FROM car_prices_valid
LIMIT 1000;

/* 18 */
DROP TABLE car_prices_valid;

CREATE TEMPORARY TABLE car_prices_valid AS
SELECT
`year` AS manufactured_year,
make,
model,
trim,
body,
transmission,
vin,
state,
`condition` AS car_condition,
odometer,
color,
interior,
seller,
mmr,
sellingprice,
saledate,
MID(saledate, 12, 4) AS sale_year,
MID(saledate, 5, 3) AS sale_monthname,
MID(saledate, 9, 2) AS sale_day,
CASE MID(saledate, 5, 3) 
	WHEN 'Jan' THEN 1
    WHEN 'Feb' THEN 2
    WHEN 'Mar' THEN 3
    WHEN 'Apr' THEN 4
    WHEN 'May' THEN 5
    WHEN 'Jun' THEN 6
    WHEN 'Jul' THEN 7
    WHEN 'Aug' THEN 8
    WHEN 'Sep' THEN 9
    WHEN 'Oct' THEN 10
    WHEN 'Nov' THEN 11
    WHEN 'Dec' THEN 12
    ELSE 'None'
END AS sale_month
FROM car_prices
WHERE body != 'Navitgation'
AND make != '';

/* 19 */
SELECT *
FROM car_prices_valid;

/* 20 */
SELECT
sale_year,
sale_month,
AVG(sellingprice)
FROM car_prices_valid
GROUP BY sale_year, sale_month
ORDER BY sale_year ASC, sale_month ASC;

/* 21 */
SELECT
sale_month,
COUNT(*)
FROM car_prices_valid
GROUP BY sale_month
ORDER BY sale_month ASC;

/* 22 */
DROP TABLE car_prices_valid;

CREATE TEMPORARY TABLE car_prices_valid AS
SELECT
`year` AS manufactured_year,
make,
model,
trim,
body,
transmission,
vin,
state,
`condition` AS car_condition,
odometer,
color,
interior,
seller,
mmr,
sellingprice,
saledate,
MID(saledate, 12, 4) AS sale_year,
MID(saledate, 5, 3) AS sale_monthname,
MID(saledate, 9, 2) AS sale_day,
CAST(CASE MID(saledate, 5, 3) 
	WHEN 'Jan' THEN 1
    WHEN 'Feb' THEN 2
    WHEN 'Mar' THEN 3
    WHEN 'Apr' THEN 4
    WHEN 'May' THEN 5
    WHEN 'Jun' THEN 6
    WHEN 'Jul' THEN 7
    WHEN 'Aug' THEN 8
    WHEN 'Sep' THEN 9
    WHEN 'Oct' THEN 10
    WHEN 'Nov' THEN 11
    WHEN 'Dec' THEN 12
    ELSE NULL
END AS UNSIGNED) AS sale_month
FROM car_prices
WHERE body != 'Navitgation'
AND make != '';

/* 23 */
SELECT
sale_monthname,
COUNT(*)
FROM car_prices_valid
GROUP BY sale_monthname;

/* 24 */
SELECT *
FROM car_prices_valid
WHERE sale_monthname = '';

/* 25 */
SELECT *
FROM car_prices_valid
WHERE saledate = '';


/* 26 */
DROP TABLE car_prices_valid;

CREATE TEMPORARY TABLE car_prices_valid AS
SELECT
`year` AS manufactured_year,
make,
model,
trim,
body,
transmission,
vin,
state,
`condition` AS car_condition,
odometer,
color,
interior,
seller,
mmr,
sellingprice,
saledate,
MID(saledate, 12, 4) AS sale_year,
MID(saledate, 5, 3) AS sale_monthname,
MID(saledate, 9, 2) AS sale_day,
CAST(CASE MID(saledate, 5, 3) 
	WHEN 'Jan' THEN 1
    WHEN 'Feb' THEN 2
    WHEN 'Mar' THEN 3
    WHEN 'Apr' THEN 4
    WHEN 'May' THEN 5
    WHEN 'Jun' THEN 6
    WHEN 'Jul' THEN 7
    WHEN 'Aug' THEN 8
    WHEN 'Sep' THEN 9
    WHEN 'Oct' THEN 10
    WHEN 'Nov' THEN 11
    WHEN 'Dec' THEN 12
    ELSE NULL
END AS UNSIGNED) AS sale_month
FROM car_prices
WHERE body != 'Navitgation'
AND make != ''
AND saledate != '';

/* 27 */
SELECT
make,
model,
body,
COUNT(*)
FROM car_prices_valid
GROUP BY make, model, body;

/* 28 */
SELECT
make,
model,
body,
COUNT(*)
FROM car_prices_valid
GROUP BY make, model, body
ORDER BY body ASC, COUNT(*) DESC;

/* 29 */
SELECT
make,
model,
body,
COUNT(*),
RANK() OVER (ORDER BY COUNT(*) DESC)
FROM car_prices_valid
GROUP BY make, model, body
ORDER BY body ASC, COUNT(*) DESC;

/* 30 */
SELECT
make,
model,
body,
COUNT(*),
RANK() OVER (PARTITION BY body ORDER BY COUNT(*) DESC) AS body_rank
FROM car_prices_valid
GROUP BY make, model, body
ORDER BY body ASC, COUNT(*) DESC;

/* 31 */
SELECT
make,
model,
body,
num_sales,
body_rank
FROM (
	SELECT
	make,
	model,
	body,
	COUNT(*) AS num_sales,
	RANK() OVER (PARTITION BY body ORDER BY COUNT(*) DESC) AS body_rank
	FROM car_prices_valid
	GROUP BY make, model, body
) s
WHERE body_rank <= 5
ORDER BY body ASC, num_sales DESC;

/* 32 */
SELECT
make,
model,
vin,
sale_year,
sale_month,
sale_day,
sellingprice
FROM car_prices_valid;

/* 33 */
SELECT
make,
model,
vin,
sale_year,
sale_month,
sale_day,
sellingprice,
AVG(sellingprice) OVER (PARTITION BY make, model) AS avg_model
FROM car_prices_valid;

/* 34 */
SELECT
make,
model,
vin,
sale_year,
sale_month,
sale_day,
sellingprice,
avg_model
FROM (
	SELECT
	make,
	model,
	vin,
	sale_year,
	sale_month,
	sale_day,
	sellingprice,
	AVG(sellingprice) OVER (PARTITION BY make, model) AS avg_model
	FROM car_prices_valid
) s
WHERE sellingprice > avg_model;

/* 35 */
SELECT
make,
model,
vin,
sale_year,
sale_month,
sale_day,
sellingprice,
avg_model,
sellingprice / avg_model AS price_ratio
FROM (
	SELECT
	make,
	model,
	vin,
	sale_year,
	sale_month,
	sale_day,
	sellingprice,
	AVG(sellingprice) OVER (PARTITION BY make, model) AS avg_model
	FROM car_prices_valid
) s
WHERE sellingprice > avg_model
ORDER BY price_ratio DESC;


/* 36 */

SELECT
car_condition,
COUNT(*) AS num_sales,
AVG(sellingprice) AS avg_sale_price
FROM car_prices_valid
GROUP BY car_condition
ORDER BY car_condition;

/* 37 */
SELECT
CASE
	WHEN car_condition BETWEEN 0 AND 9 THEN '0 to 9'
    WHEN car_condition BETWEEN 10 AND 19 THEN '10 to 19'
    WHEN car_condition BETWEEN 20 AND 29 THEN '20 to 29'
    WHEN car_condition BETWEEN 30 AND 39 THEN '30 to 39'
    WHEN car_condition BETWEEN 40 AND 49 THEN '40 to 49'
END AS car_condition_bucket,
COUNT(*) AS num_sales,
AVG(sellingprice) AS avg_sale_price
FROM car_prices_valid
GROUP BY car_condition_bucket
ORDER BY car_condition_bucket;

/* 38 */
SELECT
odometer,
COUNT(*) AS num_sales,
AVG(sellingprice) AS avg_sale_price
FROM car_prices_valid
GROUP BY odometer;

/* 39 */
SELECT
CASE
	WHEN odometer < 100000 THEN '0 - 99999'
    WHEN odometer < 200000 THEN '100,000 - 199,999'
    WHEN odometer < 300000 THEN '200,000 - 299,999'
    WHEN odometer < 400000 THEN '300,000 - 399,999'
    WHEN odometer < 500000 THEN '400,000 - 499,999'
    WHEN odometer < 600000 THEN '500,000 - 599,999'
    WHEN odometer < 700000 THEN '600,000 - 699,999'
    WHEN odometer < 800000 THEN '700,000 - 799,999'
    WHEN odometer < 900000 THEN '800,000 - 899,999'
    WHEN odometer < 1000000 THEN '900,000 - 999,999'
END AS odometer_bucket,
COUNT(*) AS num_sales,
AVG(sellingprice) AS avg_sale_price
FROM car_prices_valid
GROUP BY odometer_bucket
ORDER BY odometer_bucket ASC;

/* 40 */
SELECT
make,
COUNT(model) AS num_models,
COUNT(*) AS num_sales,
MIN(sellingprice) AS min_price,
MAX(sellingprice) AS max_price
FROM car_prices_valid
GROUP BY make;

/* 41 */
SELECT
make,
COUNT(DISTINCT model) AS num_models,
COUNT(*) AS num_sales,
MIN(sellingprice) AS min_price,
MAX(sellingprice) AS max_price
FROM car_prices_valid
GROUP BY make;


/* 42 */
SELECT
make,
COUNT(DISTINCT model) AS num_models,
COUNT(*) AS num_sales,
MIN(sellingprice) AS min_price,
MAX(sellingprice) AS max_price,
AVG(sellingprice) AS avg_price
FROM car_prices_valid
GROUP BY make
ORDER BY avg_price DESC;

/* 43 */
SELECT
manufactured_year,
make,
model,
trim,
body,
transmission,
vin,
state,
car_condition,
odometer,
color,
interior,
seller,
mmr,
sellingprice,
saledate,
sale_year,
sale_month,
sale_day
FROM car_prices_valid;


/* 44 */
SELECT
manufactured_year,
make,
model,
trim,
body,
transmission,
vin,
state,
car_condition,
odometer,
color,
interior,
seller,
mmr,
sellingprice,
saledate,
sale_year,
sale_month,
sale_day,
COUNT(*) OVER (PARTITION BY vin) AS vin_sales
FROM car_prices_valid;


/* 45 */
SELECT
manufactured_year,
make,
model,
trim,
body,
transmission,
vin,
state,
car_condition,
odometer,
color,
interior,
seller,
mmr,
sellingprice,
saledate,
sale_year,
sale_month,
sale_day,
COUNT(*) OVER (PARTITION BY vin) AS vin_sales
FROM car_prices_valid;

/* 46 */
SELECT
manufactured_year,
make,
model,
trim,
body,
transmission,
vin,
state,
car_condition,
odometer,
color,
interior,
seller,
mmr,
sellingprice,
saledate,
sale_year,
sale_month,
sale_day,
vin_sales
FROM (
	SELECT
	manufactured_year,
	make,
	model,
	trim,
	body,
	transmission,
	vin,
	state,
	car_condition,
	odometer,
	color,
	interior,
	seller,
	mmr,
	sellingprice,
	saledate,
	sale_year,
	sale_month,
	sale_day,
	COUNT(*) OVER (PARTITION BY vin) AS vin_sales
	FROM car_prices_valid
) s
WHERE vin_sales > 1
ORDER BY vin ASC;