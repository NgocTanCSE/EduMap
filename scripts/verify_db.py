# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.


import sqlite3
import os
import sys
import urllib.request

DB_PATH = './data/edumap.db'
GITHUB_URL = 'https://raw.githubusercontent.com/NgocTanCSE/EduMap/main/frontend/public/edumap.db'
MIN_SIZE = 1_000_000  


def _ensure_table(conn, table_name, ddl):
    """Create a table if it doesn't exist (idempotent)."""
    existing = conn.execute(
        "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
        (table_name,)
    ).fetchone()
    if not existing:
        conn.execute(f'CREATE TABLE {table_name} ({ddl})')
        conn.commit()
        print(f'  [verify_db] created table: {table_name}')


def _ensure_column(conn, table_name, column_name, col_type="TEXT"):
    """Add a column to a SQLite table if it doesn't exist (idempotent)."""
    existing = {row[1] for row in conn.execute(f'PRAGMA table_info({table_name})').fetchall()}
    if column_name not in existing:
        conn.execute(f'ALTER TABLE "{table_name}" ADD COLUMN "{column_name}" {col_type}')
        conn.commit()
        print(f'  [verify_db] added column: {table_name}.{column_name}')


def main():
    size = os.path.getsize(DB_PATH)
    print(f'  edumap.db initial size: {size} bytes')

    if size < MIN_SIZE:
        print(f'  ⚠️  edumap.db is only {size} bytes — corrupted, downloading from GitHub...')
        urllib.request.urlretrieve(GITHUB_URL, DB_PATH)
        size = os.path.getsize(DB_PATH)
        print(f'  edumap.db downloaded from GitHub: {size} bytes')

    if size < MIN_SIZE:
        print(f'  ❌ CRITICAL: edumap.db is still only {size} bytes after GitHub fallback!')
        sys.exit(1)

    conn = sqlite3.connect(DB_PATH)
    n_tables = conn.execute(
        "SELECT count(*) FROM sqlite_master WHERE type='table'"
    ).fetchone()[0]
    print(f'  Tables: {n_tables}')

    if n_tables == 0:
        print('  ❌ CRITICAL: edumap.db has no tables — invalid SQLite!')
        sys.exit(1)

    _ensure_table(conn, "chat_histories", """
        id TEXT PRIMARY KEY,
        user_id TEXT,
        message TEXT NOT NULL,
        response TEXT NOT NULL,
        context TEXT,
        created_at DATETIME DEFAULT CURRENT_TIMESTAMP
    """)
    _ensure_column(conn, "jobs", "image_url", "TEXT")
    _ensure_column(conn, "learning_materials", "thumbnail_url", "TEXT")
    conn.close()

    conn2 = sqlite3.connect(DB_PATH)
    has_chat = conn2.execute(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='chat_histories'"
    ).fetchone() is not None
    conn2.close()
    print(f'  chat_histories table: {"✅ ensured" if has_chat else "❌ missing"}')

    print('  ✅ edumap.db is valid SQLite database')


if __name__ == '__main__':
    main()
