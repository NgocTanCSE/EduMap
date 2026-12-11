# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""Nạp sách tiếng Anh thật từ OpenLibrary (openlibrary.org) vào `learning_materials`.

OpenLibrary là API mở, KHÔNG cần key, không giới hạn thương mại — phù hợp khi
Tavily hết quota. Mỗi sách thật lấy từ `/subjects/{subject}.json`: title, tác giả,
năm, OLID, ảnh bìa. Không sinh dòng nào bằng random/LLM.

Dùng:
  DB_TYPE=postgres DB_HOST=... python3 crawlers/openlibrary_seed.py
  python3 crawlers/openlibrary_seed.py --dry-run --limit 20
"""

import argparse
import datetime
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from db_utils import get_conn, upsert_rows, make_session

BASE = "https://openlibrary.org"
COVERS_BY_ID = "https://covers.openlibrary.org/b/id"

# subject OpenLibrary -> (nhãn tiếng Việt, độ khó)
SUBJECTS = {
    "education": ("Giáo dục", "Cơ bản"),
    "teaching": ("Giảng dạy", "Trung cấp"),
    "mathematics": ("Toán học", "Trung cấp"),
    "physics": ("Vật lý", "Trung cấp"),
    "chemistry": ("Hoá học", "Trung cấp"),
    "biology": ("Sinh học", "Trung cấp"),
    "computer_science": ("Khoa học máy tính", "Trung cấp"),
    "artificial_intelligence": ("Trí tuệ nhân tạo", "Nâng cao"),
    "machine_learning": ("Học máy", "Nâng cao"),
    "data_science": ("Khoa học dữ liệu", "Nâng cao"),
    "engineering": ("Kỹ thuật", "Trung cấp"),
    "economics": ("Kinh tế", "Trung cấp"),
    "business": ("Kinh doanh", "Cơ bản"),
    "language_arts": ("Ngôn ngữ", "Cơ bản"),
    "history": ("Lịch sử", "Cơ bản"),
    "geography": ("Địa lý", "Cơ bản"),
    "environment": ("Môi trường", "Trung cấp"),
    "psychology": ("Tâm lý học", "Trung cấp"),
}


def _provenance(url: str, day: str) -> str:
    return f"Nguồn chính thức: {url} · Kiểm chứng: {day}"


def fetch_subject(session, subject: str, limit: int) -> list:
    url = f"{BASE}/subjects/{subject}.json?limit={limit}"
    try:
        r = session.get(url, timeout=30)
        if r.status_code != 200:
            print(f"  [openlibrary] {subject}: HTTP {r.status_code}")
            return []
        data = r.json()
    except Exception as exc:
        print(f"  [openlibrary] {subject}: {type(exc).__name__}: {exc}")
        return []
    return data.get("works") or []


FICTION_TAGS = ("fiction", "juvenile fiction", "novel", "stories", "poetry", "drama")

# Chỉ nhận sách mà subject CHÍNH (tag khớp) đúng chủ đề — OpenLibrary trả
# catalog lẫn lộn (một cuốn tiểu thuyết có 30 tag phụ gồm cả "Teaching").
ACCEPT_TAGS = {
    "education": ("education", "teaching", "educational psychology", "school management"),
    "mathematics": ("mathematics", "algebra", "geometry", "calculus", "statistics"),
    "physics": ("physics", "mechanics", "thermodynamics", "electromagnetism"),
    "chemistry": ("chemistry", "organic chemistry", "biochemistry"),
    "biology": ("biology", "botany", "zoology", "genetics"),
    "computer_science": ("computer science", "programming", "algorithms", "software engineering"),
    "artificial_intelligence": ("artificial intelligence", "machine learning", "neural networks"),
    "machine_learning": ("machine learning", "deep learning", "data mining"),
    "data_science": ("data science", "big data", "data analysis"),
    "engineering": ("engineering", "mechanical engineering", "civil engineering"),
    "economics": ("economics", "microeconomics", "macroeconomics"),
    "business": ("business", "management", "marketing", "accounting"),
    "language_arts": ("language arts", "linguistics", "grammar", "literature"),
    "history": ("history", "world history", "vietnam history"),
    "geography": ("geography", "cartography", "earth sciences"),
    "environment": ("environment", "ecology", "sustainability", "climate"),
    "psychology": ("psychology", "cognitive psychology", "educational psychology"),
}


def _is_relevant(work: dict, subject: str) -> bool:
    """Sách phải có tag khớp chủ đề VÀ không phải hư cấu."""
    tags = [str(t).lower() for t in (work.get("subject") or [])]
    if not tags:
        return False
    if any(f in " ".join(tags) for f in FICTION_TAGS):
        return False
    wanted = ACCEPT_TAGS.get(subject, ())
    return any(w in " ".join(tags) for w in wanted)


def to_row(work: dict, subject: str, label: str, level: str, day: str) -> dict | None:
    title = (work.get("title") or "").strip()
    if not title:
        return None
    if not _is_relevant(work, subject):
        return None
    key = work.get("key") or ""
    olid = key.rsplit("/", 1)[-1] if key else ""
    if not olid:
        return None
    authors = work.get("authors") or []
    author = ", ".join(
        (a.get("name") or "").strip() for a in authors if (a.get("name") or "").strip()
    )[:200]
    year = work.get("first_publish_year")
    source_url = f"{BASE}{key}"
    cover = work.get("cover_id")
    image = f"{COVERS_BY_ID}/{cover}-M.jpg?default=false" if cover else None
    desc = f"{title}"
    if author:
        desc += f" — {author}"
    if year:
        desc += f" ({year})"
    desc += f". Chủ đề: {label}."
    desc += f"\n\n{_provenance(source_url, day)}"
    return {
        "title": title[:255],
        "description": desc[:4000],
        "type": "ebook",
        "subject": label,
        "grade": level,
        "file_url": source_url,
        "thumbnail_url": image,
        "tags": [subject, "openlibrary", "book"],
        "status": "published",
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--limit", type=int, default=30, help="sách mỗi chủ đề")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    day = datetime.date.today().isoformat()
    session = make_session()
    rows, seen = [], set()
    for subject, (label, level) in SUBJECTS.items():
        works = fetch_subject(session, subject, args.limit)
        kept = 0
        for work in works:
            row = to_row(work, subject, label, level, day)
            if not row or row["title"] in seen:
                continue
            seen.add(row["title"])
            rows.append(row)
            kept += 1
        print(f"  [openlibrary] {subject}: {len(works)} fetched, {kept} kept")

    print(f"[openlibrary] total rows: {len(rows)}")
    if args.dry_run:
        for r in rows[:3]:
            print("  sample:", r["title"][:70], "|", r["subject"], "|", (r.get("thumbnail_url") or "—")[:60])
        return
    if not rows:
        print("[openlibrary] 0 rows — bỏ qua ghi DB")
        return
    conn = get_conn()
    try:
        res = upsert_rows(conn, "learning_materials", rows, ["title"])
        print(f"[openlibrary] learning_materials: {res}")
    finally:
        conn.close()


if __name__ == "__main__":
    main()
