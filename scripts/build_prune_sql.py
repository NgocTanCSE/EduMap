# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""Sinh SQL lọc dữ liệu về đúng vùng "Thành phố Đồng Nai" (2025).

Đơn vị hành chính mới = Đồng Nai + Bình Dương + Bà Rịa–Vũng Tàu.
Ranh giới lấy từ geoBoundaries `geoBoundaries-VNM-ADM1_simplified.geojson`
(CC BY 4.0), gộp 3 tỉnh thành một MULTIPOLYGON.

Sinh ra `backend/src/database/migrations/prune_outside_dongnai.sql`:
  - xoá bản ghi nằm NGOÀI đa giác Đồng Nai ở các bảng có toạ độ;
  - KHÔNG xoá dòng do người dùng tạo (created_by IS NOT NULL);
  - in số dòng đã xoá theo từng bảng.

Dùng: python3 scripts/build_prune_sql.py
"""

import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GEO = os.path.join(ROOT, "frontend/public/geo/dong-nai-focus.json")
OUT = os.path.join(ROOT, "backend/src/database/migrations/prune_outside_dongnai.sql")


def wkt_multipolygon(payload: dict) -> str:
    geom = payload["features"][0]["geometry"]

    def ring(r):
        return "(" + ", ".join(f"{x} {y}" for x, y in r) + ")"

    return "MULTIPOLYGON(" + ", ".join(
        "(" + ", ".join(ring(r) for r in poly) + ")" for poly in geom["coordinates"]
    ) + ")"


# Bảng + cột toạ độ (GEOGRAPHY hoặc lat/lng) cần lọc.
GEO_TABLES = [
    # (table, kind, lon_lat_or_geom)
    ("locations", "geom", "coordinates"),
    ("map_points", "geom", "location"),
    ("shared_items", "latlng", ("lng", "lat")),
    ("resources", "latlng", ("lng", "lat")),
    ("resource_requests", "latlng", ("lng", "lat")),
    ("internships", "geom", "location_point"),
    ("learning_spots", "geom", "location"),
    ("educational_points", "geom", "location"),
    ("donation_campaigns", "geom", "location_point"),
    ("events", "geom", "location_point"),
    ("green_challenges", "latlng", ("lng", "lat")),
    ("summer_campaigns", "latlng", ("lng", "lat")),
]


def main() -> None:
    payload = json.load(open(GEO, encoding="utf-8"))
    polygon = wkt_multipolygon(payload)

    parts = [
        "-- ============================================================================",
        "-- EduMap — LỌC DỮ LIỆU VỀ ĐÚNG VÙNG \"THÀNH PHỐ ĐỒNG NAI\" (2025)",
        "-- ============================================================================",
        "-- Vùng mới = Đồng Nai + Bình Dương + Bà Rịa–Vũng Tàu.",
        "-- Ranh giới: geoBoundaries VNM-ADM1 simplified (CC BY 4.0).",
        "--",
        "-- Xoá mọi bản ghi nằm NGOÀI đa giác; chỉ xoá dòng crawler/seed",
        "-- (created_by IS NULL) nên ghim người dùng tự tạo được giữ lại.",
        "-- Idempotent: chạy lại không còn gì để xoá.",
        "-- Sinh bởi scripts/build_prune_sql.py",
        "-- ============================================================================",
        "",
        "DO $$",
        "DECLARE",
        "    n int;",
        "    dn geometry := ST_GeomFromText($wkt$" + polygon + "$wkt$, 4326);",
        "BEGIN",
    ]

    for table, kind, cols in GEO_TABLES:
        if kind == "geom":
            where = (
                f"({cols} IS NOT NULL AND NOT ST_Intersects({cols}::geometry, dn))"
            )
        else:
            lng, lat = cols
            where = (
                f"({lng} IS NOT NULL AND {lat} IS NOT NULL "
                f"AND NOT ST_Intersects("
                f"ST_SetSRID(ST_MakePoint({lng}, {lat}), 4326), dn))"
            )
        # `created_by` chỉ có ở vài bảng; đọc qua to_jsonb để an toàn mọi bảng.
        user_guard = f"AND (to_jsonb({table}.*)->>'created_by') IS NULL"
        parts += [
            f"    BEGIN",
            f"        DELETE FROM {table}",
            f"         WHERE {where}",
            f"           {user_guard};",
            f"        GET DIAGNOSTICS n = ROW_COUNT;",
            f"        IF n > 0 THEN",
            f"            RAISE NOTICE '{table}: removed % rows outside Dong Nai', n;",
            f"        END IF;",
            f"    EXCEPTION WHEN others THEN",
            f"        RAISE WARNING '{table}: skip (% )', SQLERRM;",
            f"    END;",
            "",
        ]

    parts += [
        "END $$;",
        "",
        "-- Kiểm chứng: số dòng còn lại mỗi bảng",
        "-- SELECT 'locations' t, count(*) FROM locations",
        "-- UNION ALL SELECT 'map_points', count(*) FROM map_points",
        "-- UNION ALL SELECT 'shared_items', count(*) FROM shared_items",
        "-- UNION ALL SELECT 'resources', count(*) FROM resources;",
    ]

    sql = "\n".join(parts) + "\n"
    open(OUT, "w", encoding="utf-8").write(sql)
    print(f"Đã ghi {OUT} ({len(sql.splitlines())} dòng, {len(sql)/1024:.0f} KB)")


if __name__ == "__main__":
    main()
