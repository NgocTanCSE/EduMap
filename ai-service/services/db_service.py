# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

import os
import uuid
import time
import threading
from dotenv import load_dotenv

try:
    import psycopg2
    from psycopg2.extras import RealDictCursor, Json
    from psycopg2 import sql as pg_sql
    HAS_PSYCOPG2 = True
except ImportError:
    HAS_PSYCOPG2 = False
    psycopg2 = None
    RealDictCursor = None
    Json = None
    pg_sql = None

import json as _json

load_dotenv()


class DBService:
    def __init__(self):
        self.conn = None
        self._conn_lock = threading.Lock()
        # Connect in the background so app import + health check never block on
        # a slow remote Postgres (Render free tier needs ~12s+ across retries).
        threading.Thread(target=self._connect_with_retry, daemon=True).start()

    def _ensure_conn(self):
        """Best-effort lazy connect for the first query if the background
        connect has not succeeded yet."""
        if self.conn is None:
            with self._conn_lock:
                if self.conn is None:
                    self._connect_with_retry(max_retries=1, delay=0)

    @staticmethod
    def _coerce_user_id(user_id):
        """chat_histories.user_id la UUID. Bien ky tu sang UUID hop le
        (UUID that rang chi -> dung thang; chuoi khac -> uuid5 on dinh).
        Trach loi 'invalid input syntax for type uuid' khi client gui user_id khong phai UUID."""
        if user_id is None or user_id == "":
            return None
        if isinstance(user_id, uuid.UUID):
            return user_id
        try:
            return uuid.UUID(str(user_id))
        except (ValueError, TypeError, AttributeError):
            return uuid.uuid5(uuid.NAMESPACE_DNS, str(user_id))

    def _connect_with_retry(self, max_retries=3, delay=1):
        for i in range(max_retries):
            try:
                self.conn = psycopg2.connect(
                    host=os.getenv("DB_HOST", "localhost"),
                    port=os.getenv("DB_PORT", "5432"),
                    database=os.getenv("DB_DATABASE", "edumap_db"),
                    user=os.getenv("DB_USERNAME", "admin"),
                    password=os.getenv("DB_PASSWORD", "password123"),
                    connect_timeout=3
                )
                print("DB connection successful")
                return
            except Exception as e:
                print(f"DB connection attempt {i+1}/{max_retries} failed: {e}")
                if i < max_retries - 1:
                    time.sleep(delay)
        print("DB connection FAILED after all retries")






    TYPE_NAME_MAP = {
        1: 'university', 2: 'school', 3: 'library', 4: 'bookstore',
        5: 'lab', 6: 'wifi', 7: 'green', 8: 'cafe', 9: 'restaurant',
    }

    def _rollback(self):
        """Reset an aborted PostgreSQL transaction on the shared connection.

        A failed statement leaves the connection's transaction in an aborted
        state, which makes EVERY subsequent statement fail with
        'current transaction is aborted'. Rolling back clears that state so a
        single bad query does not take the whole request down.
        """
        try:
            if self.conn:
                self.conn.rollback()
        except Exception:
            pass

    def _category_to_type_id(self, category):
        """Map a category name/string to the map_points.type_id integer."""
        if category is None:
            return None
        key = str(category).strip().lower()
        for tid, name in self.TYPE_NAME_MAP.items():
            if key == name:
                return tid

        try:
            val = int(key)
            return val if val in self.TYPE_NAME_MAP else None
        except (TypeError, ValueError):
            return None

    def get_user_events(self, limit=1000):
        self._ensure_conn()
        if not self.conn: return []
        try:
            with self.conn.cursor(cursor_factory=RealDictCursor) as cur:
                cur.execute("SELECT * FROM user_events ORDER BY created_at DESC LIMIT %s", (limit,))
                return cur.fetchall()
        except Exception as e:
            print(f"Error fetching user events: {e}")
            self._rollback()
            return []

    def get_education_stats(self, year=2024):
        self._ensure_conn()
        if not self.conn: return []
        try:
            with self.conn.cursor(cursor_factory=RealDictCursor) as cur:
                cur.execute("SELECT * FROM education_stats WHERE year = %s", (year,))
                return cur.fetchall()
        except Exception as e:
            print(f"Error fetching education stats: {e}")
            self._rollback()
            return []

    def get_education_stats_all(self):
        self._ensure_conn()
        if not self.conn: return []
        try:
            with self.conn.cursor(cursor_factory=RealDictCursor) as cur:
                cur.execute("SELECT * FROM education_stats ORDER BY year DESC")
                return cur.fetchall()
        except Exception as e:
            print(f"Error fetching all education stats: {e}")
            self._rollback()
            return []

    def get_nearby_locations(self, lat, lng, radius_km=5.0, category=None, limit=50):
        self._ensure_conn()
        if not self.conn: return []
        try:
            with self.conn.cursor(cursor_factory=RealDictCursor) as cur:
                query = """
                    SELECT id, name, description, type_id, address, city, district,
                           ST_X(location::geometry) as lng, ST_Y(location::geometry) as lat,
                           rating_avg, rating_count, verified
                    FROM map_points
                    WHERE ST_DWithin(location, ST_MakePoint(%s, %s)::geography, %s)
                """
                params = [lng, lat, radius_km * 1000]

                type_filter = self._category_to_type_id(category) if category else None
                if type_filter is not None:
                    query += " AND type_id = %s"
                    params.append(type_filter)

                query += " ORDER BY ST_Distance(location, ST_MakePoint(%s, %s)::geography) LIMIT %s"
                params.extend([lng, lat, limit])

                cur.execute(query, params)
                rows = cur.fetchall()


                for row in rows:
                    row['type'] = self.TYPE_NAME_MAP.get(row.get('type_id'), 'other')
                    row['category_id'] = row.get('type_id')
                    row['is_verified'] = row.get('verified')
                return rows
        except Exception as e:
            print(f"Error fetching nearby locations: {e}")
            self._rollback()
            return []

    def get_locations_for_analysis(self):
        self._ensure_conn()
        if not self.conn: return []
        try:
            with self.conn.cursor(cursor_factory=RealDictCursor) as cur:
                cur.execute("""
                    SELECT id, name, type_id as type,
                           ST_X(location) as lng, ST_Y(location) as lat
                    FROM map_points
                    WHERE location IS NOT NULL
                """)
                return cur.fetchall()
        except Exception as e:
            print(f"Error fetching locations for analysis: {e}")
            self._rollback()
            return []

    def save_chat_history(self, user_id: str, message: str, response: str, sources: list, context: dict = None):
        self._ensure_conn()
        if not self.conn: return None
        try:
            ctx = dict(context or {})
            if sources:
                ctx["sources"] = sources
            with self.conn.cursor(cursor_factory=RealDictCursor) as cur:
                cur.execute("""
                    INSERT INTO chat_histories (user_id, message, response, context)
                    VALUES (%s, %s, %s, %s)
                    RETURNING id
                """, (str(self._coerce_user_id(user_id)), message, response, Json(ctx)))
                self.conn.commit()
                return cur.fetchone()
        except Exception as e:
            print(f"Error saving chat history: {e}")
            self.conn.rollback()
            return None

    def get_chat_history(self, user_id: str, limit: int = 50):
        self._ensure_conn()
        if not self.conn: return []
        try:
            with self.conn.cursor(cursor_factory=RealDictCursor) as cur:
                cur.execute("""
                    SELECT id, message, response, context, created_at
                    FROM chat_histories
                    WHERE user_id = %s
                    ORDER BY created_at DESC
                    LIMIT %s
                """, (str(self._coerce_user_id(user_id)), limit))
                return cur.fetchall()
        except Exception as e:
            print(f"Error fetching chat history: {e}")
            self._rollback()
            return []

if __name__ == '__main__':
    pass






if HAS_PSYCOPG2 and os.getenv("DB_TYPE", "postgres").lower() != "sqlite":
    db_service = DBService()
else:
    db_service = None
    if os.getenv("DB_TYPE", "postgres").lower() == "sqlite":
        print("PostgreSQL disabled (DB_TYPE=sqlite) — AI service relies on backend for data access, no direct DB needed.")
    else:
        print("psycopg2 not available — DBService disabled.")
