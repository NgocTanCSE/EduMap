# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""
eval_endpoint_latency.py — measured response time of the read endpoints users
hit first. Reports p50/p95/max per endpoint so a regression on the free tier
(1 vCPU, cold starts) is visible as a number, not a feeling.

Run against a deployed host:
    EDUMAP_API=https://edumap-api-lgub.onrender.com python3 scripts/eval/eval_endpoint_latency.py

Warm-up: the free tier sleeps after ~15 idle minutes, so the first request is a
cold start. The script issues one warm-up request per endpoint and excludes it
from the statistics (it is reported separately as `cold_start_ms`).
"""

from __future__ import annotations

import json
import os
import statistics
import time
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(ROOT, "scripts", "eval", "results")
SAMPLES = int(os.getenv("EVAL_SAMPLES", "5"))

ENDPOINTS = [
    ("map_pois_province", "/api/map/pois?minLat=10.32&maxLat=11.55&minLng=106.36&maxLng=107.56"),
    ("map_pois_small_bbox", "/api/map/pois?minLat=10.94&maxLat=10.99&minLng=106.84&maxLng=106.89"),
    ("map_stats", "/api/map/stats"),
    ("map_featured_pins", "/api/map/featured-pins"),
    ("map_categories", "/api/map/categories"),
    ("scholarships", "/api/scholarships?limit=20"),
    ("career_jobs", "/api/career/jobs?limit=20"),
    ("community_posts", "/api/community/posts?limit=20"),
]


def timed(url: str, timeout: float = 90.0) -> tuple[float, int]:
    started = time.perf_counter()
    try:
        with urllib.request.urlopen(url, timeout=timeout) as resp:
            resp.read()
            status = resp.status
    except urllib.error.HTTPError as exc:
        exc.read()
        status = exc.code
    except Exception:  # noqa: BLE001
        status = 0
    return (time.perf_counter() - started) * 1000.0, status


def main() -> int:
    api = os.getenv("EDUMAP_API", "").strip().rstrip("/")
    if not api:
        print("Đặt EDUMAP_API=https://<host> để đo độ trễ.")
        return 1

    report = {"api": api, "samples": SAMPLES, "endpoints": {}}
    for name, path in ENDPOINTS:
        url = f"{api}{path}"
        cold_ms, cold_status = timed(url)
        values = []
        statuses = []
        for _ in range(SAMPLES):
            elapsed, status = timed(url)
            values.append(elapsed)
            statuses.append(status)
        values_sorted = sorted(values)
        p95_index = min(len(values_sorted) - 1, int(round(0.95 * (len(values_sorted) - 1))))
        entry = {
            "status": statuses[-1],
            "cold_start_ms": round(cold_ms),
            "cold_start_status": cold_status,
            "p50_ms": round(statistics.median(values)),
            "p95_ms": round(values_sorted[p95_index]),
            "max_ms": round(max(values)),
            "ok": all(s == 200 for s in statuses),
        }
        report["endpoints"][name] = entry
        flag = "ok " if entry["ok"] else "ERR"
        print(
            f"  [{flag}] {name:<22} p50={entry['p50_ms']:>6}ms p95={entry['p95_ms']:>6}ms "
            f"max={entry['max_ms']:>6}ms cold={entry['cold_start_ms']}ms status={entry['status']}"
        )

    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, "endpoint_latency.json")
    with open(out_path, "w", encoding="utf-8") as fh:
        json.dump(report, fh, ensure_ascii=False, indent=2)
    print(f"\nWrote {out_path}")
    failing = [n for n, e in report["endpoints"].items() if not e["ok"]]
    return 0 if not failing else 1


if __name__ == "__main__":
    raise SystemExit(main())
