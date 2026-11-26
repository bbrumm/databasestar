DROP TABLE calendar_days;

/*
SQL 01
*/

SELECT
order_date,
EXTRACT('Day' FROM order_date) AS daynum,
TO_CHAR(order_date, 'Day') AS dayname
FROM cust_order;

/*
SQL 02
*/

SELECT
co.order_id,
co.order_date,
c.first_name,
c.last_name,
sm.method_name,
sm.cost AS shipping_cost
FROM cust_order co
INNER JOIN customer c ON co.customer_id = c.customer_id 
INNER JOIN shipping_method sm ON co.shipping_method_id = sm.method_id;



/*
SQL 03
*/

SELECT
co.order_id,
co.order_date,
DATE_PART('dow', co.order_date) AS daynum,
c.first_name,
c.last_name,
sm.method_name,
sm.cost AS shipping_cost
FROM cust_order co
INNER JOIN customer c ON co.customer_id = c.customer_id 
INNER JOIN shipping_method sm ON co.shipping_method_id = sm.method_id;


/*
SQL 04
*/

SELECT
co.order_id,
co.order_date,
DATE_PART('dow', co.order_date) AS daynum,
CASE DATE_PART('dow', order_date)
  WHEN 0 THEN 1
  WHEN 6 THEN 1
  ELSE 0
END is_weekend,
c.first_name,
c.last_name,
sm.method_name,
sm.cost AS shipping_cost
FROM cust_order co
INNER JOIN customer c ON co.customer_id = c.customer_id 
INNER JOIN shipping_method sm ON co.shipping_method_id = sm.method_id;

/*
SQL 05
*/

CREATE TABLE calendar_days (
  day_id INT,
  calendar_date DATE,
  calendar_year SMALLINT,
  calendar_quarter SMALLINT,
  calendar_quarter_name VARCHAR(10),
  calendar_month SMALLINT,
  calendar_month_longname VARCHAR(20),
  calendar_month_shortname VARCHAR(5),
  calendar_week_of_year SMALLINT,
  calendar_week_of_month SMALLINT,
  calendar_day_of_week SMALLINT,
  calendar_day_of_year SMALLINT,
  calendar_day_of_month SMALLINT,
  calendar_day_longname VARCHAR(20),
  calendar_day_shortname VARCHAR(5),
  is_weekend SMALLINT,
  is_holiday SMALLINT,
  is_workday SMALLINT,
  holiday_description VARCHAR(100),
  CONSTRAINT pk_calendar PRIMARY KEY (day_id)
);

/*
SQL 06
*/

INSERT INTO calendar_days (day_id)
SELECT *
FROM generate_series(1, '2030-12-31'::date - '2000-01-01'::date);

/*
SQL 07
*/

UPDATE calendar_days
SET calendar_date = '1999-12-31'::date + (INTERVAL '1' DAY * day_id);

/*
SQL 08
*/

UPDATE calendar_days
SET calendar_year = DATE_PART('year', calendar_date),
calendar_quarter = EXTRACT(quarter FROM calendar_date),
calendar_month = DATE_PART('month', calendar_date),
calendar_quarter_name = 'Q' || calendar_quarter || ' ' || calendar_year,
calendar_day_of_year = DATE_PART('doy', calendar_date),
calendar_day_of_week = DATE_PART('dow', calendar_date),
calendar_day_of_month = DATE_PART('day', calendar_date),
calendar_day_longname = TO_CHAR(calendar_date, 'Day'),
calendar_day_shortname = TO_CHAR(calendar_date, 'Dy'),
calendar_week_of_year = DATE_PART('week', calendar_date),
calendar_month_longname = TO_CHAR(calendar_date, 'Month'),
calendar_month_shortname = TO_CHAR(calendar_date, 'Mon');


/*
SQL 09
*/

UPDATE calendar_days
SET is_weekend = CASE
	WHEN calendar_day_of_week = 0 THEN 1
	WHEN calendar_day_of_week = 6 THEN 1
	ELSE 0
	END,
calendar_week_of_month = CASE
	WHEN calendar_day_of_month BETWEEN 1 AND 7 THEN 1
	WHEN calendar_day_of_month BETWEEN 8 AND 14 THEN 2
	WHEN calendar_day_of_month BETWEEN 15 AND 21 THEN 3
	WHEN calendar_day_of_month BETWEEN 22 AND 28 THEN 4
	ELSE 5
END;



/*
SQL 10
*/

UPDATE calendar_days
SET is_holiday = 1,
holiday_description = 'Martin Luther King Jr. birthday'
WHERE calendar_month = 1
AND calendar_day_of_week = 2
AND calendar_week_of_month = 3;


/*
SQL 11
*/

UPDATE calendar_days
SET is_holiday = 1,
holiday_description = 'New Year''s Day'
WHERE calendar_month = 1
AND calendar_day_of_month = 1
AND is_weekend = 0;


/*
SQL 12
*/

UPDATE calendar_days
SET is_holiday = 1,
holiday_description = 'New Year''s Day holiday'
WHERE (
  calendar_month = 1 
  AND calendar_day_of_month = 2 
  AND calendar_day_of_week = 1
) -- falls on a Sun, so it is Mon the 2nd
OR (
  calendar_month = 1 
  AND calendar_day_of_month = 3 
  AND calendar_day_of_week = 1
); -- Sat, so it is Mon the 3rd



/*
SQL 13
*/

UPDATE calendar_days
SET is_holiday = 0
WHERE is_holiday IS NULL;

/*
SQL 14
*/

UPDATE calendar_days
SET is_workday = CASE
	WHEN is_weekend = 1 OR is_holiday = 1 THEN 0
	ELSE 1
END;


/*
SQL 15
*/

SELECT *
FROM calendar_days
ORDER BY calendar_date ASC;


/*
SQL 16
*/

SELECT
co.order_id,
co.order_date,
cd.is_weekend,
c.first_name,
c.last_name,
sm.method_name,
sm.cost AS shipping_cost
FROM cust_order co
INNER JOIN customer c ON co.customer_id = c.customer_id 
INNER JOIN shipping_method sm ON co.shipping_method_id = sm.method_id
LEFT JOIN calendar_days cd ON co.order_date::date = cd.calendar_date;


/*
SQL 17
*/

SELECT
cd.calendar_quarter_name,
cd.calendar_month_shortname,
COUNT(*) AS order_count
FROM cust_order co
LEFT JOIN calendar_days cd ON co.order_date::date = cd.calendar_date
GROUP BY cd.calendar_year, cd.calendar_quarter_name, calendar_quarter, cd.calendar_month_shortname, calendar_month
ORDER BY cd.calendar_year ASC, cd.calendar_quarter ASC, cd.calendar_month ASC;