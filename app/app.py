"""Equipment Loans API - Flask + MySQL (RDS). Runs on EC2 behind gunicorn."""
import os

import pymysql
from flask import Flask, jsonify, request

app = Flask(__name__)

ALLOWED_STATUS = {"available", "borrowed", "maintenance"}
FIELDS = ("name", "category", "status", "borrower", "due_date")


def db():
    return pymysql.connect(
        host=os.environ["DB_HOST"],
        user=os.environ["DB_USER"],
        password=os.environ["DB_PASSWORD"],
        database=os.environ.get("DB_NAME", "loans"),
        cursorclass=pymysql.cursors.DictCursor,
        autocommit=True,
        connect_timeout=5,
    )


def init_db():
    with db() as conn, conn.cursor() as cur:
        cur.execute(
            """CREATE TABLE IF NOT EXISTS equipment (
                 id INT AUTO_INCREMENT PRIMARY KEY,
                 name VARCHAR(100) NOT NULL,
                 category VARCHAR(50) DEFAULT '',
                 status VARCHAR(20) NOT NULL DEFAULT 'available',
                 borrower VARCHAR(100) DEFAULT '',
                 due_date DATE NULL,
                 created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
               )"""
        )


def row(item):
    if item and item.get("due_date"):
        item["due_date"] = item["due_date"].isoformat()
    if item and item.get("created_at"):
        item["created_at"] = item["created_at"].isoformat()
    return item


@app.get("/health")
def health():
    """Connectivity check: proves EC2 -> RDS works."""
    with db() as conn, conn.cursor() as cur:
        cur.execute("SELECT VERSION() AS mysql_version")
        return jsonify(status="ok", **cur.fetchone())


@app.post("/equipment")
def create():
    d = request.get_json(silent=True) or {}
    if not d.get("name"):
        return jsonify(error="name is required"), 400
    status = d.get("status", "available")
    if status not in ALLOWED_STATUS:
        return jsonify(error=f"status must be one of {sorted(ALLOWED_STATUS)}"), 400
    with db() as conn, conn.cursor() as cur:
        cur.execute(
            "INSERT INTO equipment (name, category, status, borrower, due_date) VALUES (%s,%s,%s,%s,%s)",
            (d["name"], d.get("category", ""), status, d.get("borrower", ""), d.get("due_date")),
        )
        cur.execute("SELECT * FROM equipment WHERE id=%s", (cur.lastrowid,))
        return jsonify(row(cur.fetchone())), 201


@app.get("/equipment")
def list_all():
    with db() as conn, conn.cursor() as cur:
        cur.execute("SELECT * FROM equipment ORDER BY id")
        return jsonify([row(r) for r in cur.fetchall()])


@app.get("/equipment/<int:eid>")
def get_one(eid):
    with db() as conn, conn.cursor() as cur:
        cur.execute("SELECT * FROM equipment WHERE id=%s", (eid,))
        item = cur.fetchone()
    return (jsonify(row(item)), 200) if item else (jsonify(error="not found"), 404)


@app.put("/equipment/<int:eid>")
def update(eid):
    d = request.get_json(silent=True) or {}
    updates = {k: d[k] for k in FIELDS if k in d}
    if not updates:
        return jsonify(error=f"provide at least one of {list(FIELDS)}"), 400
    if "status" in updates and updates["status"] not in ALLOWED_STATUS:
        return jsonify(error=f"status must be one of {sorted(ALLOWED_STATUS)}"), 400
    sets = ", ".join(f"{k}=%s" for k in updates)  # keys come from the FIELDS whitelist
    with db() as conn, conn.cursor() as cur:
        cur.execute(f"UPDATE equipment SET {sets} WHERE id=%s", (*updates.values(), eid))
        cur.execute("SELECT * FROM equipment WHERE id=%s", (eid,))
        item = cur.fetchone()
    return (jsonify(row(item)), 200) if item else (jsonify(error="not found"), 404)


@app.delete("/equipment/<int:eid>")
def delete(eid):
    with db() as conn, conn.cursor() as cur:
        cur.execute("DELETE FROM equipment WHERE id=%s", (eid,))
        deleted = cur.rowcount
    return (jsonify(deleted=eid), 200) if deleted else (jsonify(error="not found"), 404)


# Create the table on startup (retry-safe; fails fast if RDS is unreachable).
init_db()

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=80)
