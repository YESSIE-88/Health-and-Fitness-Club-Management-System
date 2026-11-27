# database connection and query helpers
"""
Each call opens a fresh connection and runs inside a single transaction:
commits on success, rolls back on any exception, always closes.

For multi-statement operations (e.g. booking a PT session), use
``with db.cursor() as cur:`` directly so all statements share one
transaction.
"""
from contextlib import contextmanager

import psycopg2
import psycopg2.errors
import psycopg2.extras

from app import config


@contextmanager
def cursor():
    """Yield a dict-cursor inside a transaction."""
    conn = psycopg2.connect(**config.dsn())
    try:
        with conn:  # commits on exit, rolls back on exception
            with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
                yield cur
    finally:
        conn.close()


def fetch_one(sql: str, params: tuple | None = None) -> dict | None:
    with cursor() as cur:
        cur.execute(sql, params)
        row = cur.fetchone()
        return dict(row) if row else None


def fetch_all(sql: str, params: tuple | None = None) -> list[dict]:
    with cursor() as cur:
        cur.execute(sql, params)
        return [dict(r) for r in cur.fetchall()]


def execute(sql: str, params: tuple | None = None) -> dict | None:
    """Run a statement; return the RETURNING row if the statement has one."""
    with cursor() as cur:
        cur.execute(sql, params)
        if cur.description is not None:
            row = cur.fetchone()
            return dict(row) if row else None
        return None