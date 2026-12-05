```sql
WITH paid_totals AS (
    SELECT o.customer_id            AS customer_id,
           SUM(ol.qty * ol.unit_price) AS total
    FROM orders AS o
    JOIN order_lines AS ol ON ol.order_id = o.id
    WHERE o.status = 'paid'
      AND o.ordered_at >= '2025-01-01'
      AND o.ordered_at <= '2025-12-31'
    GROUP BY o.customer_id
),
ranked AS (
    SELECT c.country            AS country,
           c.name               AS customer,
           c.id                 AS customer_id,
           ROUND(p.total, 2)    AS total,
           ROW_NUMBER() OVER (
               PARTITION BY c.country
               ORDER BY p.total DESC, c.id ASC
           )                    AS rn
    FROM paid_totals AS p
    JOIN customers  AS c ON c.id = p.customer_id
)
SELECT country,
       customer,
       total
FROM ranked
WHERE rn = 1
ORDER BY total DESC, country ASC;
```