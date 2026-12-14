-- BookNook database: tables + seed data.
-- Postgres runs every *.sql file in /docker-entrypoint-initdb.d/ ONCE,
-- the first time it starts with an EMPTY data directory.

-- Owned by catalog-java
CREATE TABLE books (
    id      BIGSERIAL PRIMARY KEY,
    title   TEXT           NOT NULL,
    author  TEXT           NOT NULL DEFAULT 'Unknown',
    genre   TEXT           NOT NULL DEFAULT 'General',
    price   NUMERIC(8, 2)  NOT NULL CHECK (price >= 0),
    stock   INTEGER        NOT NULL DEFAULT 0 CHECK (stock >= 0)
);

-- Owned by orders-dotnet
CREATE TABLE orders (
    id          BIGSERIAL PRIMARY KEY,
    book_id     BIGINT         NOT NULL,
    customer    TEXT           NOT NULL,
    quantity    INTEGER        NOT NULL CHECK (quantity > 0),
    unit_price  NUMERIC(8, 2)  NOT NULL,
    created_at  TIMESTAMPTZ    NOT NULL DEFAULT now()
);

INSERT INTO books (title, author, genre, price, stock) VALUES
  ('The Phoenix Project',          'Gene Kim',          'DevOps',      899.00, 12),
  ('The DevOps Handbook',          'Gene Kim',          'DevOps',     1299.00,  8),
  ('Site Reliability Engineering', 'Betsy Beyer',       'DevOps',     1499.00,  5),
  ('Docker Deep Dive',             'Nigel Poulton',     'Containers',  699.00, 20),
  ('Kubernetes Up and Running',    'Brendan Burns',     'Containers', 1199.00, 10),
  ('Clean Code',                   'Robert C. Martin',  'Programming', 799.00, 15),
  ('The Pragmatic Programmer',     'Hunt and Thomas',   'Programming', 999.00,  7);

INSERT INTO orders (book_id, customer, quantity, unit_price) VALUES
  (1, 'asha',  1,  899.00),
  (4, 'asha',  1,  699.00),
  (1, 'ravi',  2,  899.00),
  (2, 'ravi',  1, 1299.00),
  (4, 'meera', 1,  699.00),
  (5, 'meera', 1, 1199.00);
