```sql
WITH customer_totals AS (
    SELECT
        c.id,
        c.name AS customer,
        c.country,
        SUM(ol.qty * ol.unit_price) AS total_amount
    FROM customers c
    JOIN orders o ON c.id = o.customer_id
    JOIN order_lines ol ON o.id = ol.order_id
    WHERE o.status = 'paid'
      AND o.ordered_at BETWEEN '2025-01-01' AND '2025-12-31'
    GROUP BY c.id
),
ranked_customers AS (
    SELECT
        country,
        customer,
        total_amount,
        ROW_NUMBER() OVER (
            PARTITION BY country 
            ORDER BY total_amount DESC, id ASC
        ) AS rank
    FROM customer_totals
)
SELECT
    country,
    customer,
    ROUND(total_amount, 2) AS total
FROM ranked_customers
WHERE rank = 1
ORDER BY total DESC, country ASC;
```