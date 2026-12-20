CREATE DATABASE IF NOT EXISTS olist;
USE olist;

-- ============================================================
-- Olist star schema for MySQL 8.0  (TESTED on MySQL 8.0.46)
-- Needs MySQL 8.0+ (window functions). Not supported on 5.7.
-- ============================================================
SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS fact_order_items, fact_orders, dim_customers, dim_sellers, dim_products, dim_date;
SET FOREIGN_KEY_CHECKS = 1;

CREATE TABLE dim_date (
    `date`              DATE PRIMARY KEY,
    `year`              INT,
    `quarter`           INT,
    month_num           INT,
    month_name          VARCHAR(3),
    `year_month`        VARCHAR(7),          -- YEAR_MONTH is reserved in MySQL: always use backticks
    `weekday`           VARCHAR(3),
    weekday_num         INT,
    is_weekend          INT,
    in_analysis_window  INT                  -- 1 = Jan 2017 - Aug 2018
);

CREATE TABLE dim_customers (
    customer_id         VARCHAR(32) PRIMARY KEY,   -- one per ORDER
    customer_unique_id  VARCHAR(32),               -- the real person
    zip_prefix          INT,
    city                VARCHAR(100),
    state               CHAR(2),
    lat                 DECIMAL(9,6),
    lng                 DECIMAL(9,6),
    INDEX idx_cust_unique (customer_unique_id)
);

CREATE TABLE dim_sellers (
    seller_id   VARCHAR(32) PRIMARY KEY,
    zip_prefix  INT,
    city        VARCHAR(100),
    state       CHAR(2),
    lat         DECIMAL(9,6),
    lng         DECIMAL(9,6)
);

CREATE TABLE dim_products (
    product_id            VARCHAR(32) PRIMARY KEY,
    category              VARCHAR(100),
    product_category_name VARCHAR(100),
    name_length           INT,
    description_length    INT,
    photos_qty            INT,
    weight_g              INT,
    length_cm             INT,
    height_cm             INT,
    width_cm              INT
);

CREATE TABLE fact_orders (
    order_id                       VARCHAR(32) PRIMARY KEY,
    customer_id                    VARCHAR(32),
    order_status                   VARCHAR(20),
    order_purchase_timestamp       DATETIME,
    order_approved_at              DATETIME,
    order_delivered_carrier_date   DATETIME,
    order_delivered_customer_date  DATETIME,
    order_estimated_delivery_date  DATETIME,
    purchase_date                  DATE,
    purchase_year                  INT,
    purchase_month                 VARCHAR(7),
    delivery_days                  INT,
    delay_days                     INT,
    is_late                        INT,
    is_delivered                   INT,
    is_valid_order                 INT,
    dq_delivered_no_date           INT,
    dq_carrier_before_purchase     INT,
    customer_unique_id             VARCHAR(32),
    order_revenue                  DECIMAL(12,2),
    order_freight                  DECIMAL(12,2),
    n_items                        INT,
    total_payment                  DECIMAL(12,2),
    n_payments                     INT,
    max_installments               INT,
    main_payment_type              VARCHAR(20),
    review_score                   INT,
    customer_order_number          INT,
    INDEX idx_orders_cust (customer_id),
    INDEX idx_orders_date (purchase_date),
    INDEX idx_orders_unique (customer_unique_id),
    CONSTRAINT fk_orders_cust FOREIGN KEY (customer_id) REFERENCES dim_customers(customer_id),
    CONSTRAINT fk_orders_date FOREIGN KEY (purchase_date) REFERENCES dim_date(`date`)
);

CREATE TABLE fact_order_items (
    order_id            VARCHAR(32),
    order_item_id       INT,
    product_id          VARCHAR(32),
    seller_id           VARCHAR(32),
    shipping_limit_date DATETIME,
    price               DECIMAL(12,2),
    freight_value       DECIMAL(12,2),
    customer_id         VARCHAR(32),
    purchase_date       DATE,
    order_status        VARCHAR(20),
    is_valid_order      INT,
    item_total          DECIMAL(12,2),
    PRIMARY KEY (order_id, order_item_id),
    INDEX idx_items_product (product_id),
    INDEX idx_items_seller (seller_id),
    CONSTRAINT fk_items_order   FOREIGN KEY (order_id)   REFERENCES fact_orders(order_id),
    CONSTRAINT fk_items_product FOREIGN KEY (product_id) REFERENCES dim_products(product_id),
    CONSTRAINT fk_items_seller  FOREIGN KEY (seller_id)  REFERENCES dim_sellers(seller_id),
    CONSTRAINT fk_items_date    FOREIGN KEY (purchase_date) REFERENCES dim_date(`date`)
);
