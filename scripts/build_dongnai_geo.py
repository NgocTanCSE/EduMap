# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""Sinh GeoJSON ranh giới cho bản đồ Đồng Nai (§43).

Tải `geoBoundaries-VNM-ADM1_simplified.geojson` (CC BY 4.0) rồi ghi ra:

  frontend/public/geo/dong-nai-focus.json      — gộp 3 tỉnh thành 1 MultiPolygon
                                                 (Đồng Nai + Bình Dương + BR-VT)
  frontend/public/geo/dong-nai-neighbors.json  — các tỉnh lân cận để vẽ mờ + nhãn

Toạ độ làm tròn 4 chữ số thập phân (~11 m) để file nhẹ.

Dùng: python3 scripts/build_dongnai_geo.py
"""

import json
import os
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "frontend/public/geo")

ADM1_URL = (
    "https://www.geoboundaries.org/data/snapshots/"
    "1c423398df24ddf6e730b116567d2181c9782778d0459c3f3b76ca2f9f12b6bc/"
    "gbOpen/VNM/ADM1/geoBoundaries-VNM-ADM1_simplified.geojson"
)

FOCUS = ["Đồng Nai", "Bình Dương", "Bà Rịa–Vũng Tàu"]
NEIGHBORS = [
    "Bình Phước", "Bình Thuận", "Lâm Đồng", "Tây Ninh",
    "Long An", "Tiền Giang", "Ho Chi Minh",
]


def round_coords(coords, dec: int = 4):
    if isinstance(coords[0], (int, float)):
        return [round(coords[0], dec), round(coords[1], dec)]
    return [round_coords(c, dec) for c in coords]


def polygons(feature: dict):
    geom = feature["geometry"]
    if geom["type"] == "Polygon":
        return [geom["coordinates"]]
    return geom["coordinates"]


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    print(f"Tải {ADM1_URL}")
    req = urllib.request.Request(ADM1_URL, headers={"User-Agent": "EduMap/1.0"})
    with urllib.request.urlopen(req, timeout=120) as resp:
        src = json.loads(resp.read().decode("utf-8"))

    feats = {f["properties"]["shapeName"]: f for f in src["features"]}

    missing = [n for n in FOCUS + NEIGHBORS if n not in feats]
    if missing:
        raise SystemExit(f"Không tìm thấy tỉnh: {missing}")

    rings = []
    for name in FOCUS:
        for poly in polygons(feats[name]):
            rings.append(round_coords(poly))

    focus = {
        "type": "FeatureCollection",
        "features": [
            {
                "type": "Feature",
                "properties": {
                    "name": "Thành phố Đồng Nai",
                    "isFocus": True,
                    "parts": FOCUS,
                },
                "geometry": {"type": "MultiPolygon", "coordinates": rings},
            }
        ],
    }

    neighbors = {"type": "FeatureCollection", "features": []}
    for name in NEIGHBORS:
        geom = feats[name]["geometry"]
        neighbors["features"].append(
            {
                "type": "Feature",
                "properties": {"name": name, "isFocus": False},
                "geometry": {
                    "type": geom["type"],
                    "coordinates": round_coords(geom["coordinates"]),
                },
            }
        )

    focus_path = os.path.join(OUT_DIR, "dong-nai-focus.json")
    neigh_path = os.path.join(OUT_DIR, "dong-nai-neighbors.json")
    with open(focus_path, "w", encoding="utf-8") as fh:
        json.dump(focus, fh, ensure_ascii=False, separators=(",", ":"))
    with open(neigh_path, "w", encoding="utf-8") as fh:
        json.dump(neighbors, fh, ensure_ascii=False, separators=(",", ":"))

    # In bbox để đồng bộ với frontend/src/lib/dongnai-geo.ts và backend map.rs
    xs, ys = [], []
    for poly in rings:
        for ring in poly:
            for x, y in ring:
                xs.append(x)
                ys.append(y)
    print(f"focus   {os.path.getsize(focus_path)/1024:.1f} KB")
    print(f"neigh   {os.path.getsize(neigh_path)/1024:.1f} KB")
    print(f"bbox    S={min(ys):.4f} W={min(xs):.4f} N={max(ys):.4f} E={max(xs):.4f}")
    print(f"center  [{(min(ys)+max(ys))/2:.4f}, {(min(xs)+max(xs))/2:.4f}]")


if __name__ == "__main__":
    main()
