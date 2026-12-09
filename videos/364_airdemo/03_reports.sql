-- Total spend per customer, including customers with no orders
-- Run after 01_create_tables.sql and 02_insert_data.sql

SELECT
    c.customer_id,
    c.first_name,
    c.last_name,
    COALESCE(SUM(oi.quantity * p.price), 0) AS total_spend
FROM customer c
LEFT JOIN customer_order co ON co.customer_id = c.customer_id
LEFT JOIN order_item oi ON oi.order_id = co.order_id
LEFT JOIN product p ON p.product_id = oi.product_id
GROUP BY c.customer_id, c.first_name, c.last_name
ORDER BY c.customer_id;