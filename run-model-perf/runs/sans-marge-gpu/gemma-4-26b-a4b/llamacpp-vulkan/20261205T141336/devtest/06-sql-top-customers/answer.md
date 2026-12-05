```sql
SELECT
  country,
  customer,
  total
FROM (
  SELECT
    c.country,
    c.name AS customer,
    ROUND(SUM(ol.qty * ol.unit_price), 2) AS total,
    ROW_NUMBER() OVER (
      PARTITION BY c.country
      ORDER BY SUM(ol.qty * ol.unit_price) DESC, c.id ASC
    ) AS rnk
  FROM customers c
  JOIN orders o ON c.id = o.customer_id
  JOIN order_lines ol ON o.id = ol.order_id
  WHERE o.status = 'paid'
    AND o.ordered_at LIKE '2025-%'
  GROUP BY c.id
)
WHERE rnk = 1
ORDER BY total DESC, country ASC;
```