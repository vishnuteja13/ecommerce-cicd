-- E-Commerce Platform — PostgreSQL init
-- Runs once on first container start

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Users table
CREATE TABLE IF NOT EXISTS "user" (
    id            SERIAL PRIMARY KEY,
    email         VARCHAR(120) UNIQUE NOT NULL,
    password_hash VARCHAR(200) NOT NULL,
    full_name     VARCHAR(100),
    is_active     BOOLEAN DEFAULT TRUE,
    created_at    TIMESTAMP DEFAULT NOW()
);

-- Products table
CREATE TABLE IF NOT EXISTS product (
    id          SERIAL PRIMARY KEY,
    name        VARCHAR(200) NOT NULL,
    description TEXT,
    price       NUMERIC(10,2) NOT NULL,
    stock       INTEGER DEFAULT 0,
    category    VARCHAR(100),
    image_url   VARCHAR(500),
    is_active   BOOLEAN DEFAULT TRUE,
    created_at  TIMESTAMP DEFAULT NOW()
);

-- Orders table
CREATE TABLE IF NOT EXISTS "order" (
    id           SERIAL PRIMARY KEY,
    user_id      INTEGER NOT NULL,
    status       VARCHAR(50) DEFAULT 'pending',
    total_amount NUMERIC(10,2) NOT NULL,
    created_at   TIMESTAMP DEFAULT NOW(),
    updated_at   TIMESTAMP DEFAULT NOW()
);

-- Order items
CREATE TABLE IF NOT EXISTS order_item (
    id         SERIAL PRIMARY KEY,
    order_id   INTEGER REFERENCES "order"(id) ON DELETE CASCADE,
    product_id INTEGER NOT NULL,
    quantity   INTEGER NOT NULL,
    unit_price NUMERIC(10,2) NOT NULL
);

-- Payments table
CREATE TABLE IF NOT EXISTS payment (
    id             SERIAL PRIMARY KEY,
    order_id       INTEGER NOT NULL,
    user_id        INTEGER NOT NULL,
    amount         NUMERIC(10,2) NOT NULL,
    status         VARCHAR(50) DEFAULT 'pending',
    transaction_id VARCHAR(100) UNIQUE,
    payment_method VARCHAR(50),
    created_at     TIMESTAMP DEFAULT NOW()
);

-- Seed demo products
INSERT INTO product (name, description, price, stock, category) VALUES
    ('Wireless Headphones',  'Noise-cancelling BT headphones', 2999.00,  50, 'Electronics'),
    ('Laptop Stand',         'Adjustable aluminium stand',     1499.00, 100, 'Accessories'),
    ('Mechanical Keyboard',  'TKL RGB mechanical keyboard',   3499.00,  30, 'Electronics'),
    ('USB-C Hub 7-in-1',     'Multi-port USB-C adapter',       999.00,  75, 'Accessories'),
    ('Webcam 1080p',         'Full HD webcam with mic',        1999.00,  40, 'Electronics')
ON CONFLICT DO NOTHING;

-- Indexes for performance
CREATE INDEX IF NOT EXISTS idx_product_category ON product(category);
CREATE INDEX IF NOT EXISTS idx_order_user_id    ON "order"(user_id);
CREATE INDEX IF NOT EXISTS idx_order_item_order ON order_item(order_id);
CREATE INDEX IF NOT EXISTS idx_payment_order    ON payment(order_id);
