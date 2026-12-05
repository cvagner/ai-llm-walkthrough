SQLite schema:

```sql
CREATE TABLE customers (id INTEGER PRIMARY KEY, name TEXT NOT NULL, country TEXT NOT NULL);
CREATE TABLE orders (id INTEGER PRIMARY KEY, customer_id INTEGER NOT NULL REFERENCES customers(id),
                     ordered_at TEXT NOT NULL,          -- ISO 8601 date 'YYYY-MM-DD'
                     status TEXT NOT NULL);             -- 'paid', 'refunded' or 'pending'
CREATE TABLE order_lines (order_id INTEGER NOT NULL REFERENCES orders(id), product TEXT NOT NULL,
                          qty INTEGER NOT NULL, unit_price REAL NOT NULL);
```

Write one SQL query that returns, for each country, the customer with the highest total amount
(sum of qty * unit_price) of **paid** orders placed in **2025**. Columns: `country`, `customer`, `total`
(rounded to 2 decimals). Ties: the customer with the smallest id wins. Countries with no paid 2025 order
are not listed. Order by `total` descending, then `country` ascending.
