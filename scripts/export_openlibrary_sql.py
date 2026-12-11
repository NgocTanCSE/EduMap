# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""Xuất danh sách sách OpenLibrary thành file SQL idempotent để nạp vào Supabase.

Agent không có kết nối DB production nên không tự ghi được — script này tạo
`backend/src/database/migrations/seed_openlibrary_books.sql` để chủ repo chạy tay
(hoặc để workflow crawl-nightly tự chạy).

Dùng: python3 scripts/export_openlibrary_sql.py --limit 25
"""

import argparse
import datetime
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "crawlers"))

from db_utils import make_session  # noqa: E402
from openlibrary_seed import SUBJECTS, fetch_subject, to_row  # noqa: E402

OUT = os.path.join(ROOT, "backend/src/database/migrations/seed_openlibrary_books.sql")

NORMALIZE_TAGS = """DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='learning_materials'
                 AND column_name='tags' AND data_type='jsonb') THEN
        ALTER TABLE learning_materials ADD COLUMN IF NOT EXISTS tags_tmp TEXT[];
        UPDATE learning_materials SET tags_tmp = CASE
            WHEN tags IS NULL THEN ARRAY[]::text[]
            WHEN jsonb_typeof(tags) = 'array'
                THEN (SELECT COALESCE(array_agg(e), ARRAY[]::text[]) FROM jsonb_array_elements_text(tags) e)
            ELSE ARRAY[tags #>> '{}']
        END;
        ALTER TABLE learning_materials DROP COLUMN tags;
        ALTER TABLE learning_materials RENAME COLUMN tags_tmp TO tags;
        ALTER TABLE learning_materials ALTER COLUMN tags SET DEFAULT '{}'::text[];
        ALTER TABLE learning_materials ALTER COLUMN tags SET NOT NULL;
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'normalize learning_materials.tags: %', SQLERRM;
END $$;
"""


def tags_sql(tags_json) -> str:
    """`learning_materials.tags` là TEXT[] trên production (schema.sql ghi JSONB).
    Dùng ARRAY[...] để tương thích cả hai: Postgres tự cast text[] -> jsonb? Không.
    Chọn TEXT[] vì đó là kiểu thật của DB đang chạy."""
    if isinstance(tags_json, list):
        items = tags_json
    else:
        try:
            items = json.loads(tags_json)
        except Exception:
            items = []
    if not items:
        return "ARRAY[]::text[]"
    return "ARRAY[" + ", ".join(sql_str(str(i)) for i in items) + "]::text[]"


def sql_str(value):
    if value is None:
        return "NULL"
    return "'" + str(value).replace("'", "''") + "'"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--limit", type=int, default=25)
    args = ap.parse_args()

    day = datetime.date.today().isoformat()
    session = make_session()
    rows, seen = [], set()
    for subject, (label, level) in SUBJECTS.items():
        for work in fetch_subject(session, subject, args.limit):
            row = to_row(work, subject, label, level, day)
            if not row or row["title"] in seen:
                continue
            seen.add(row["title"])
            rows.append(row)
        print(f"  {subject}: tổng tới giờ {len(rows)}")

    parts = [
        "-- Sách thật từ OpenLibrary (openlibrary.org) — không cần API key.",
        f"-- Sinh tự động {day} bởi scripts/export_openlibrary_sql.py",
        "-- Idempotent: chỉ chèn khi title chưa tồn tại.",
        "",
        NORMALIZE_TAGS,
        "",
    ]
    for r in rows:
        parts.append(
            "INSERT INTO learning_materials "
            "(title, description, type, subject, grade, file_url, thumbnail_url, tags, status, created_at, updated_at)\n"
            f"SELECT {sql_str(r['title'])}, {sql_str(r['description'])}, {sql_str(r['type'])}, "
            f"{sql_str(r['subject'])}, {sql_str(r['grade'])}, {sql_str(r['file_url'])}, "
            f"{sql_str(r['thumbnail_url'])}, {tags_sql(r['tags'])}, 'published', NOW(), NOW()\n"
            "WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = "
            f"{sql_str(r['title'])});"
        )
    parts.append("")
    parts.append(f"-- Tổng {len(rows)} sách.")
    open(OUT, "w", encoding="utf-8").write("\n".join(parts))
    print(f"\nĐã ghi {OUT} ({len(rows)} sách)")


if __name__ == "__main__":
    main()
