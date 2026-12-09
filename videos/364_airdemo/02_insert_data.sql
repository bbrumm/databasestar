-- Air demo: sample data for the online shop
-- Run after 01_create_tables.sql

INSERT INTO customer (customer_id, first_name, last_name, email) VALUES
(1, 'Sarah', 'Nguyen', 'sarah.nguyen@example.com'),
(2, 'James', 'Patel', 'james.patel@example.com'),
(3, 'Emma', 'Wilson', 'emma.wilson@example.com');

INSERT INTO product (product_id, product_name, price) VALUES
(1, 'Mechanical Keyboard', 129.00),
(2, 'Wireless Mouse', 49.50),
(3, 'USB-C Hub', 79.95),
(4, 'Monitor Stand', 59.00),
(7, 'Laptop Stand', 69.00);

INSERT INTO customer_order (order_id, customer_id, order_date) VALUES
(101, 1, '2026-11-02'),
(102, 2, '2026-11-05'),
(103, 3, '2026-11-09');

INSERT INTO order_item (order_id, product_id, quantity) VALUES
(101, 1, 1),
(101, 2, 2),
(102, 3, 1),
(103, 7, 1),
(103, 4, 2);
