from datetime import datetime, timezone
import hashlib
import os
import sqlite3
from pathlib import Path


class DailyQuota:
    def __init__(self, database_path: str, daily_limit: int):
        self.database_path = database_path
        self.daily_limit = daily_limit
        if database_path != ":memory:":
            Path(database_path).parent.mkdir(parents=True, exist_ok=True)
        with self._connect() as connection:
            connection.execute(
                """CREATE TABLE IF NOT EXISTS daily_usage (
                    client_hash TEXT NOT NULL,
                    usage_date TEXT NOT NULL,
                    request_count INTEGER NOT NULL,
                    PRIMARY KEY (client_hash, usage_date)
                )"""
            )
            connection.execute(
                """CREATE TABLE IF NOT EXISTS ai_trace_logs (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    created_at TEXT NOT NULL,
                    usage_date TEXT NOT NULL,
                    endpoint TEXT NOT NULL,
                    provider TEXT NOT NULL,
                    input_summary TEXT NOT NULL,
                    output_summary TEXT NOT NULL,
                    decision TEXT NOT NULL,
                    retries_used INTEGER NOT NULL DEFAULT 0,
                    error_message TEXT
                )"""
            )

    def _client_hash(self, client_address: str | None) -> str:
        return hashlib.sha256((client_address or "unknown").encode()).hexdigest()

    def consume(self, client_address: str | None) -> bool:
        day = datetime.now(timezone.utc).date().isoformat()
        client_hash = self._client_hash(client_address)
        with self._connect() as connection:
            connection.execute("BEGIN IMMEDIATE")
            connection.execute("DELETE FROM daily_usage WHERE usage_date < ?", (day,))
            row = connection.execute(
                "SELECT request_count FROM daily_usage WHERE client_hash=? AND usage_date=?",
                (client_hash, day),
            ).fetchone()
            count = row[0] if row else 0
            if count >= self.daily_limit:
                connection.rollback()
                return False
            connection.execute(
                """INSERT INTO daily_usage(client_hash, usage_date, request_count)
                   VALUES (?, ?, 1)
                   ON CONFLICT(client_hash, usage_date)
                   DO UPDATE SET request_count=request_count + 1""",
                (client_hash, day),
            )
            connection.commit()
        return True

    def record_trace(
        self,
        *,
        endpoint: str,
        provider: str,
        input_summary: str,
        output_summary: str,
        decision: str,
        retries_used: int = 0,
        error_message: str | None = None,
    ) -> int:
        now = datetime.now(timezone.utc)
        created_at = now.isoformat()
        usage_date = now.date().isoformat()
        with self._connect() as connection:
            cursor = connection.execute(
                """INSERT INTO ai_trace_logs(
                       created_at, usage_date, endpoint, provider,
                       input_summary, output_summary, decision, retries_used, error_message
                   ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                (
                    created_at,
                    usage_date,
                    endpoint,
                    provider,
                    input_summary[:500],
                    output_summary[:500],
                    decision,
                    retries_used,
                    error_message[:500] if error_message else None,
                ),
            )
            connection.commit()
            return int(cursor.lastrowid or 0)

    def get_usage_summary(
        self, client_address: str | None, *, limit: int = 20
    ) -> dict:
        day = datetime.now(timezone.utc).date().isoformat()
        client_hash = self._client_hash(client_address)
        with self._connect() as connection:
            row = connection.execute(
                "SELECT request_count FROM daily_usage WHERE client_hash=? AND usage_date=?",
                (client_hash, day),
            ).fetchone()
            used_today = int(row[0]) if row else 0
            trace_rows = connection.execute(
                """SELECT id, created_at, endpoint, provider, input_summary,
                          output_summary, decision, retries_used, error_message
                   FROM ai_trace_logs
                   ORDER BY id DESC
                   LIMIT ?""",
                (limit,),
            ).fetchall()

        recent_traces = [
            {
                "id": r[0],
                "created_at": r[1],
                "endpoint": r[2],
                "provider": r[3],
                "input_summary": r[4],
                "output_summary": r[5],
                "decision": r[6],
                "retries_used": r[7],
                "error_message": r[8],
            }
            for r in trace_rows
        ]
        return {
            "daily_limit": self.daily_limit,
            "used_today": used_today,
            "remaining_today": max(0, self.daily_limit - used_today),
            "recent_traces": recent_traces,
        }

    def _connect(self) -> sqlite3.Connection:
        connection = sqlite3.connect(self.database_path, timeout=10)
        connection.execute("PRAGMA busy_timeout=10000")
        return connection

