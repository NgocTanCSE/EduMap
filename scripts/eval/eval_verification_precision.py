# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""
eval_verification_precision.py — measured precision of the cross-source
"verified" flag produced by crawlers/verify_pois.py.

A pin is only flagged verified when the OSM element still exists AND Wikidata has
a same-name entity within VERIFY_MAX_DISTANCE_M. Precision matters more than
recall here: a false "verified" claims a place is confirmed when it is not.

Two modes:

  fixtures (always): a hand-labelled set of (poi, osm_result, wikidata_result)
    tuples with the expected verified flag, scored through the real `decide()`.

  live (when EDUMAP_API is set): read the current POIs, count how many carry
    `verification.status == "confirmed"`, and report the rate — the thesis needs
    "N confirmed / M checked", which is a real number, not a claim.

Run:
    python3 scripts/eval/eval_verification_precision.py
    EDUMAP_API=https://edumap-api-lgub.onrender.com python3 scripts/eval/eval_verification_precision.py
"""

from __future__ import annotations

import json
import os
import sys
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "crawlers"))
OUT_DIR = os.path.join(ROOT, "scripts", "eval", "results")

from verify_pois import decide  # noqa: E402

PRESENT = {"source": "osm", "status": "present", "ref": "node/1", "version": 2}
MISSING = {"source": "osm", "status": "missing", "ref": "node/9"}
WD_MATCH = {"source": "wikidata", "status": "name_match", "ref": "Q1", "label": "X", "distance_m": 42}
WD_NONE = {"source": "wikidata", "status": "not_found"}

# (label, poi_name, osm_result, wikidata_result, expected_verified)
FIXTURES: list[tuple[str, str, dict | None, dict | None, bool]] = [
    ("both confirm", "Trường X", PRESENT, WD_MATCH, True),
    ("wikidata missing entry", "Quán Y", PRESENT, WD_NONE, False),
    ("osm deleted upstream", "Trường Z", MISSING, WD_MATCH, False),
    ("no source_url, wikidata match", "Trường W", None, WD_MATCH, False),
    ("both unreachable", "Trường V", None, None, False),
    ("wikidata name mismatch", "Trường U", PRESENT, {"source": "wikidata", "status": "name_mismatch"}, False),
]


def evaluate_fixtures() -> dict:
    rows = []
    correct = 0
    for label, name, osm, wd, expected in FIXTURES:
        verified, verification = decide(name, osm, wd)
        ok = verified == expected
        correct += int(ok)
        rows.append(
            {
                "case": label,
                "expected_verified": expected,
                "predicted_verified": verified,
                "status": verification.get("status"),
                "ok": ok,
            }
        )
    return {
        "total": len(FIXTURES),
        "correct": correct,
        "precision": round(correct / len(FIXTURES), 3) if FIXTURES else 0.0,
        "rows": rows,
    }


def evaluate_live(api: str) -> dict | None:
    query = urllib.parse.urlencode(
        {"minLat": 10.32, "maxLat": 11.55, "minLng": 106.36, "maxLng": 107.56}
    )
    url = f"{api.rstrip('/')}/api/map/pois?{query}"
    try:
        with urllib.request.urlopen(url, timeout=90) as resp:
            payload = json.loads(resp.read().decode("utf-8"))
    except Exception as exc:  # noqa: BLE001
        return {"error": str(exc), "url": url}
    data = payload.get("data") or {}
    items = data.get("items") if isinstance(data, dict) else data
    items = items or []
    verified = 0
    with_verification = 0
    for item in items:
        verification = item.get("verification")
        if isinstance(verification, dict):
            with_verification += 1
            if verification.get("status") == "confirmed":
                verified += 1
        if item.get("verified") is True:
            verified = verified  # `verified` bool already counted above
    return {
        "total_pois": len(items),
        "pois_with_verification_record": with_verification,
        "verified_true": sum(1 for item in items if item.get("verified") is True),
        "confirmed_status": verified,
        "url": url,
    }


def main() -> int:
    fixture_report = evaluate_fixtures()
    print("Verification decision fixtures")
    print(f"  accuracy {fixture_report['correct']}/{fixture_report['total']} = {fixture_report['precision'] * 100:.1f}%")
    for row in fixture_report["rows"]:
        status = "ok " if row["ok"] else "FAIL"
        print(f"  [{status}] verified={row['predicted_verified']!s:<5} status={row['status']:<12} {row['case']}")

    report = {"fixtures": fixture_report}
    api = os.getenv("EDUMAP_API", "").strip()
    if api:
        live = evaluate_live(api)
        report["live"] = live
        print("\nLive verification coverage")
        print(f"  {json.dumps(live, ensure_ascii=False)}")

    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, "verification_precision.json")
    with open(out_path, "w", encoding="utf-8") as fh:
        json.dump(report, fh, ensure_ascii=False, indent=2)
    print(f"\nWrote {out_path}")
    return 0 if fixture_report["precision"] >= 1.0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
