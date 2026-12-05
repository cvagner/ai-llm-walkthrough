```sql
WITH paid_2025 AS (
  SELECT
    o.customer_id,
    c.country,
    c.id AS customer_id,
    c.name,
    SUM(ol.qty * ol.unit_price) AS total
  FROM orders o
  JOIN order_lines ol ON ol.order_id = o.id
  JOIN customers c ON c.id = o.customer_id
  WHERE o.status = 'paid'
    AND substr(o.ordered_at, 1, 4) = '2025'
  GROUP BY o.customer_id, c.country, c.id, c.name
)
SELECT
  country,
  name AS customer,
  ROUND(total, 2) AS total
FROM (
  SELECT
    *,
    ROW_NUMBER() OVER (PARTITION BY country ORDER BY total DESC, customer_id ASC) AS rn
  FROM paid_2025
)
WHERE rn = 1
ORDER BY total DESC, country ASC;
```