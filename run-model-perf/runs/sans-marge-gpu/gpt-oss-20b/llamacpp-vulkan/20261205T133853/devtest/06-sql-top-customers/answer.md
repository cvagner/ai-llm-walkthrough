```sql
WITH totals AS (
    SELECT
        c.country,
        c.id      AS customer_id,
        c.name    AS customer,
        SUM(ol.qty * ol.unit_price) AS total
    FROM customers c
    JOIN orders o      ON o.customer_id = c.id
    JOIN order_lines ol ON ol.order_id   = o.id
    WHERE o.status = 'paid'
      AND o.ordered_at BETWEEN '2025-01-01' AND '2025-12-31'
    GROUP BY c.country, c.id, c.name
)
SELECT
    country,
    customer,
    ROUND(total, 2) AS total
FROM (
    SELECT
        t.*,
        ROW_NUMBER() OVER (PARTITION BY country ORDER BY total DESC, customer_id ASC) AS rn
    FROM totals t
) t
WHERE rn = 1
ORDER BY total DESC, country ASC;
```