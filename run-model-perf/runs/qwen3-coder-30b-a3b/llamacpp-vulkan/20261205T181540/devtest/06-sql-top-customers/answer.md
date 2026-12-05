```sql
WITH customer_totals AS (
    SELECT 
        c.country,
        c.name AS customer,
        c.id AS customer_id,
        ROUND(SUM(ol.qty * ol.unit_price), 2) AS total
    FROM customers c
    JOIN orders o ON c.id = o.customer_id
    JOIN order_lines ol ON o.id = ol.order_id
    WHERE o.status = 'paid' 
        AND o.ordered_at LIKE '2025%'
    GROUP BY c.country, c.name, c.id
),
ranked_customers AS (
    SELECT 
        country,
        customer,
        total,
        customer_id,
        ROW_NUMBER() OVER (PARTITION BY country ORDER BY total DESC, customer_id ASC) AS rn
    FROM customer_totals
)
SELECT country, customer, total
FROM ranked_customers
WHERE rn = 1
ORDER BY total DESC, country ASC;
```