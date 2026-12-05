```sql
WITH customer_totals AS (
    SELECT c.country, c.id AS cust_id, c.name AS customer,
           SUM(ol.qty * ol.unit_price) AS total
    FROM customers c
    JOIN orders o ON o.customer_id = c.id
    JOIN order_lines ol ON ol.order_id = o.id
    WHERE o.status = 'paid'
      AND o.ordered_at LIKE '2025-%'
    GROUP BY c.country, c.id, c.name
),
ranked AS (
    SELECT country, customer, total,
           ROW_NUMBER() OVER (PARTITION BY country ORDER BY total DESC, cust_id ASC) AS rn
    FROM customer_totals
)
SELECT country, customer, ROUND(total, 2) AS total
FROM ranked
WHERE rn = 1
ORDER BY total DESC, country ASC;
```