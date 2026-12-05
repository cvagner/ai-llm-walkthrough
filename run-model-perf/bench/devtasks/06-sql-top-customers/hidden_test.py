import random, sqlite3, unittest

SCHEMA = """
CREATE TABLE customers (id INTEGER PRIMARY KEY, name TEXT NOT NULL, country TEXT NOT NULL);
CREATE TABLE orders (id INTEGER PRIMARY KEY, customer_id INTEGER NOT NULL, ordered_at TEXT NOT NULL, status TEXT NOT NULL);
CREATE TABLE order_lines (order_id INTEGER NOT NULL, product TEXT NOT NULL, qty INTEGER NOT NULL, unit_price REAL NOT NULL);
"""

def build(seed):
    rnd = random.Random(seed)
    db = sqlite3.connect(":memory:")
    db.executescript(SCHEMA)
    countries = ["FR", "DE", "ES", "IT", "BE"]
    for cid in range(1, 41):
        db.execute("INSERT INTO customers VALUES (?,?,?)", (cid, f"c{cid}", rnd.choice(countries)))
    oid = 0
    for _ in range(400):
        oid += 1
        y = rnd.choice([2024, 2025, 2025, 2026])
        db.execute("INSERT INTO orders VALUES (?,?,?,?)", (oid, rnd.randint(1, 40),
                   f"{y}-{rnd.randint(1, 12):02d}-{rnd.randint(1, 28):02d}", rnd.choice(["paid", "paid", "refunded", "pending"])))
        for _ in range(rnd.randint(1, 4)):
            db.execute("INSERT INTO order_lines VALUES (?,?,?,?)", (oid, "p", rnd.randint(1, 5), rnd.choice([5, 10, 12.5, 20])))
    # Égalité forcée : deux clients d'un pays seul ex aequo
    db.execute("INSERT INTO customers VALUES (100,'tie-b','LU')"); db.execute("INSERT INTO customers VALUES (99,'tie-a','LU')")
    for cid in (100, 99):
        oid += 1
        db.execute("INSERT INTO orders VALUES (?,?,?,?)", (oid, cid, "2025-06-01", "paid"))
        db.execute("INSERT INTO order_lines VALUES (?,?,?,?)", (oid, "p", 1, 30))
    return db

def expected(db):
    tot = {}
    for cid, name, country, amount in db.execute("""SELECT c.id, c.name, c.country, l.qty * l.unit_price
        FROM customers c JOIN orders o ON o.customer_id = c.id JOIN order_lines l ON l.order_id = o.id
        WHERE o.status = 'paid' AND o.ordered_at >= '2025-01-01' AND o.ordered_at < '2026-01-01'"""):
        k = (country, cid, name)
        tot[k] = tot.get(k, 0) + amount
    best = {}
    for (country, cid, name), t in tot.items():
        cur = best.get(country)
        if cur is None or t > cur[2] + 1e-9 or (abs(t - cur[2]) < 1e-9 and cid < cur[0]):
            best[country] = (cid, name, t)
    rows = [(c, n, round(t, 2)) for c, (cid, n, t) in best.items()]
    return sorted(rows, key=lambda r: (-r[2], r[0]))

class T(unittest.TestCase):
    def test_query(self):
        with open("solution.sql") as f:
            sql = f.read().strip().rstrip(";")
        for seed in (1, 2, 3):
            db = build(seed)
            got = [tuple(r) for r in db.execute(sql).fetchall()]
            got = [(r[0], r[1], round(r[2], 2)) for r in got]
            self.assertEqual(got, expected(db), f"seed {seed}")

if __name__ == "__main__":
    unittest.main()
