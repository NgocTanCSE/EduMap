# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""
eval_poi_dedupe.py — measured quality of the `/api/map/pois` dedupe step.

`backend/src/modules/map.rs::deduplicate_pois` collapses rows whose names are
≥0.8 similar within 200 m (so "Trường THCS Trấn Biên" and "THCS Trấn Biên" at the
same spot become one pin). This script re-implements the same distance + name
similarity rules in Python and scores them on a hand-labelled fixture set:

  * duplicates that MUST be merged (same place, different naming)
  * distinct places that MUST NOT be merged (same name, far apart — four real
    "Trường Tiểu học Kim Đồng" exist 30–75 km apart)

It also runs against the live endpoint when EDUMAP_API is set, reporting how many
rows are collapsed on a real bbox (a large collapse count there is a signal the
threshold is too aggressive).

Run:
    python3 scripts/eval/eval_poi_dedupe.py
    EDUMAP_API=https://edumap-api-lgub.onrender.com python3 scripts/eval/eval_poi_dedupe.py
"""

from __future__ import annotations

import json
import math
import os
import sys
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(ROOT, "scripts", "eval", "results")

DEDUPE_METERS = 200.0
NAME_THRESHOLD = 0.8


def haversine_m(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    r = 6_371_000.0
    dlat = math.radians(lat2 - lat1)
    dlng = math.radians(lng2 - lng1)
    a = (
        math.sin(dlat / 2) ** 2
        + math.cos(math.radians(lat1)) * math.cos(math.radians(lat2)) * math.sin(dlng / 2) ** 2
    )
    return 2 * r * math.asin(math.sqrt(min(1.0, a)))


def levenshtein(a: str, b: str) -> int:
    # Matches map.rs::levenshtein_simple (byte-based DP, rows = a).
    ab = a.encode("utf-8")
    bb = b.encode("utf-8")
    n, m = len(ab), len(bb)
    matrix = [[0] * (m + 1) for _ in range(n + 1)]
    for i in range(n + 1):
        matrix[i][0] = i
    for j in range(m + 1):
        matrix[0][j] = j
    for i in range(1, n + 1):
        for j in range(1, m + 1):
            cost = 0 if ab[i - 1] == bb[j - 1] else 1
            matrix[i][j] = min(
                matrix[i - 1][j] + 1,
                matrix[i][j - 1] + 1,
                matrix[i - 1][j - 1] + cost,
            )
    return matrix[n][m]


def name_similarity(a: str, b: str) -> float:
    sa = a.strip().lower()
    sb = b.strip().lower()
    if sa == sb:
        return 1.0
    if not sa or not sb:
        return 0.0
    longer, shorter = (sa, sb) if len(sa) > len(sb) else (sb, sa)
    # len() here is byte length to match the Rust implementation.
    lb = len(longer.encode("utf-8"))
    if lb == 0:
        return 1.0
    dist = levenshtein(longer, shorter)
    return (lb - dist) / lb


DIA = {
    "a": "a", "à": "a", "á": "a", "ả": "a", "ã": "a", "ạ": "a", "ă": "a", "ằ": "a",
    "ắ": "a", "ẳ": "a", "ẵ": "a", "ặ": "a", "â": "a", "ầ": "a", "ấ": "a", "ẩ": "a",
    "ẫ": "a", "ậ": "a", "e": "e", "è": "e", "é": "e", "ẻ": "e", "ẽ": "e", "ẹ": "e",
    "ê": "e", "ề": "e", "ế": "e", "ể": "e", "ễ": "e", "ệ": "e", "i": "i", "ì": "i",
    "í": "i", "ỉ": "i", "ĩ": "i", "ị": "i", "o": "o", "ò": "o", "ó": "o", "ỏ": "o",
    "õ": "o", "ọ": "o", "ô": "o", "ồ": "o", "ố": "o", "ổ": "o", "ỗ": "o", "ộ": "o",
    "ơ": "o", "ờ": "o", "ớ": "o", "ở": "o", "ỡ": "o", "ợ": "o", "u": "u", "ù": "u",
    "ú": "u", "ủ": "u", "ũ": "u", "ụ": "u", "ư": "u", "ừ": "u", "ứ": "u", "ử": "u",
    "ữ": "u", "ự": "u", "y": "y", "ỳ": "y", "ý": "y", "ỷ": "y", "ỹ": "y", "ỵ": "y",
    "d": "d", "đ": "d",
}


def strip_trailing_paren(raw: str) -> str:
    trimmed = (raw or "").strip()
    if not trimmed.endswith(")"):
        return trimmed
    idx = trimmed.rfind("(")
    return trimmed[:idx].strip() if idx != -1 else trimmed


def name_signature(raw: str) -> tuple[list[str], list[str]]:
    """Mirrors map.rs::name_signature — (level markers, core tokens)."""
    folded = "".join(DIA.get(c, c) for c in strip_trailing_paren(raw).lower())
    cleaned = "".join(c if (c.isalnum() or c.isspace()) else " " for c in folded)
    words = cleaned.split()
    levels: list[str] = []
    core: list[str] = []
    filler = {"truong", "tinh", "thanh", "pho", "tp", "wifi"}
    i = 0
    while i < len(words):
        w = words[i]
        nxt = words[i + 1] if i + 1 < len(words) else ""
        two = words[i + 2] if i + 2 < len(words) else ""
        three = words[i + 3] if i + 3 < len(words) else ""
        level = None
        if w == "trung" and nxt == "hoc" and two == "pho" and three == "thong":
            level, i = "thpt", i + 4
        elif w == "trung" and nxt == "hoc" and two == "co" and three == "so":
            level, i = "thcs", i + 4
        elif w == "thpt":
            level, i = "thpt", i + 1
        elif w == "thcs":
            level, i = "thcs", i + 1
        elif w == "tieu" and nxt == "hoc":
            level, i = "tieu hoc", i + 2
        elif w == "mam" and nxt == "non":
            level, i = "mam non", i + 2
        elif w == "dai" and nxt == "hoc":
            level, i = "dai hoc", i + 2
        elif w == "cao" and nxt == "dang":
            level, i = "cao dang", i + 2
        else:
            i += 1
        if level:
            if level not in levels:
                levels.append(level)
            continue
        if w not in filler and len(w) > 1:
            core.append(w)
    return levels, core


def names_are_same_place(a: str, b: str) -> bool:
    """Mirrors map.rs::names_are_same_place."""
    la, ca = name_signature(a)
    lb, cb = name_signature(b)
    if la != lb:
        return False
    if not ca or not cb:
        return name_similarity(a, b) >= 0.9
    if ca == cb:
        return True
    short, long = (ca, cb) if len(ca) <= len(cb) else (cb, ca)
    return len(short) >= 2 and all(t in long for t in short)


def is_duplicate(a: dict, b: dict) -> bool:
    return (
        haversine_m(a["lat"], a["lng"], b["lat"], b["lng"]) < DEDUPE_METERS
        and a.get("category", "") == b.get("category", "")
        and names_are_same_place(a["name"], b["name"])
    )


# (left, right, must_merge). Coordinates are real Dong Nai locations.
FIXTURES: list[tuple[dict, dict, bool]] = [
    # same place, naming variants → merge
    (
        {"name": "Trường THCS Trấn Biên", "lat": 10.9574, "lng": 106.8427, "category": "school"},
        {"name": "THCS Trấn Biên", "lat": 10.9575, "lng": 106.8428, "category": "school"},
        True,
    ),
    (
        {"name": "Trường Đại học Công nghệ Đồng Nai", "lat": 10.9844, "lng": 106.8696, "category": "university"},
        {"name": "Đại học Công nghệ Đồng Nai (DNTU)", "lat": 10.9845, "lng": 106.8697, "category": "university"},
        True,
    ),
    (
        {"name": "Thư viện tỉnh Đồng Nai", "lat": 10.9258, "lng": 106.8195, "category": "library"},
        {"name": "Thư viện Đồng Nai", "lat": 10.9259, "lng": 106.8196, "category": "library"},
        True,
    ),
    # same name, far apart → do NOT merge (four real schools share the name)
    (
        {"name": "Trường Tiểu học Kim Đồng", "lat": 10.9574, "lng": 106.8427},
        {"name": "Trường Tiểu học Kim Đồng", "lat": 11.5348, "lng": 107.5524},
        False,
    ),
    # nearby but clearly different names → do NOT merge
    (
        {"name": "Trường THPT Nguyễn Trãi", "lat": 10.9520, "lng": 106.8400, "category": "school"},
        {"name": "Trường THPT Lê Quý Đôn", "lat": 10.9522, "lng": 106.8402, "category": "school"},
        False,
    ),
    # far away, unrelated → do NOT merge
    (
        {"name": "Quán cà phê Napoli", "lat": 10.9280, "lng": 106.8290},
        {"name": "Trường Đại học Lạc Hồng", "lat": 10.9565, "lng": 106.8426},
        False,
    ),
    # same name but different category → keep (e.g. school vs its library)
    (
        {"name": "Đại học Công nghệ Đồng Nai", "lat": 10.9844, "lng": 106.8696, "category": "university"},
        {"name": "Đại học Công nghệ Đồng Nai", "lat": 10.9844, "lng": 106.8696, "category": "library"},
        False,
    ),
    # crawler "— Wifi" suffix on the same venue → merge
    (
        {"name": "The Garden House cà phê + trà", "lat": 10.9550, "lng": 106.8400, "category": "cafe"},
        {"name": "The Garden House cà phê + trà — Wifi", "lat": 10.9550, "lng": 106.8400, "category": "cafe"},
        True,
    ),
    # same chain brand, 1.5 km apart → keep both (different branches)
    (
        {"name": "Bách hóa Xanh Biên Hòa", "lat": 10.9500, "lng": 106.8300},
        {"name": "Bách hóa Xanh Biên Hòa", "lat": 10.9635, "lng": 106.8300},
        False,
    ),
]


def evaluate_fixtures() -> dict:
    rows = []
    correct = 0
    for left, right, expected in FIXTURES:
        predicted = is_duplicate(left, right)
        ok = predicted == expected
        correct += int(ok)
        rows.append(
            {
                "left": left["name"],
                "right": right["name"],
                "distance_m": round(haversine_m(left["lat"], left["lng"], right["lat"], right["lng"]), 1),
                "similarity": round(name_similarity(left["name"], right["name"]), 3),
                "expected_merge": expected,
                "predicted_merge": predicted,
                "ok": ok,
            }
        )
    return {
        "total": len(FIXTURES),
        "correct": correct,
        "accuracy": round(correct / len(FIXTURES), 3) if FIXTURES else 0.0,
        "rows": rows,
    }


def evaluate_live(api: str) -> dict | None:
    """Count how many rows the live endpoint returns for a province bbox and how
    many share an identical name within 200 m (potential over-merge check)."""
    query = urllib.parse.urlencode(
        {"minLat": 10.32, "maxLat": 11.55, "minLng": 106.36, "maxLng": 107.56}
    )
    url = f"{api.rstrip('/')}/api/map/pois?{query}"
    try:
        with urllib.request.urlopen(url, timeout=60) as resp:
            payload = json.loads(resp.read().decode("utf-8"))
    except Exception as exc:  # noqa: BLE001
        return {"error": str(exc), "url": url}
    data = payload.get("data") or {}
    items = data.get("items") if isinstance(data, dict) else data
    items = items or []
    # Same name + <200 m leftovers would mean the dedupe missed them.
    leftovers = 0
    by_name: dict[str, list[dict]] = {}
    for item in items:
        by_name.setdefault(str(item.get("name", "")).lower(), []).append(item)
    for group in by_name.values():
        for i in range(len(group)):
            for j in range(i + 1, len(group)):
                a, b = group[i], group[j]
                try:
                    if haversine_m(float(a["lat"]), float(a["lng"]), float(b["lat"]), float(b["lng"])) < DEDUPE_METERS:
                        leftovers += 1
                except (KeyError, TypeError, ValueError):
                    continue
    return {"total": len(items), "same_name_within_200m": leftovers, "url": url}


def main() -> int:
    fixture_report = evaluate_fixtures()
    print("POI dedupe fixtures")
    print(f"  accuracy {fixture_report['correct']}/{fixture_report['total']} = {fixture_report['accuracy'] * 100:.1f}%")
    for row in fixture_report["rows"]:
        status = "ok " if row["ok"] else "FAIL"
        print(
            f"  [{status}] merge={row['predicted_merge']!s:<5} dist={row['distance_m']:>7.1f}m "
            f"sim={row['similarity']:.3f}  {row['left']}  vs  {row['right']}"
        )

    report = {"fixtures": fixture_report}
    api = os.getenv("EDUMAP_API", "").strip()
    if api:
        live = evaluate_live(api)
        report["live"] = live
        print("\nLive endpoint")
        print(f"  {json.dumps(live, ensure_ascii=False)}")

    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, "poi_dedupe.json")
    with open(out_path, "w", encoding="utf-8") as fh:
        json.dump(report, fh, ensure_ascii=False, indent=2)
    print(f"\nWrote {out_path}")
    return 0 if fixture_report["accuracy"] >= 0.95 else 1


if __name__ == "__main__":
    sys.exit(main())
