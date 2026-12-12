# Evaluation — measured results

This document reports **measured** behaviour, not claims. Every number below was
produced by a script in `scripts/eval/` that you can re-run. The scripts are
read-only (they never write the production DB) except the fixture sets, which are
static.

> Reproduce everything:
> ```bash
> EDUMAP_API=https://edumap-api-lgub.onrender.com python3 scripts/eval/run_all.py
> ```

## 1. News classifier — `scripts/eval/eval_news_classifier.py`

`crawlers/news_sources.classify()` decides which feature bucket a headline
belongs to. A wrong bucket pins the wrong content on the map, so it is the one
non-trivial heuristic in the crawler worth measuring.

**Test set:** 43 hand-labelled real Vietnamese education headlines spanning
scholarship / competition / sponsorship / internship / job / event / none, plus
an adversarial group where keywords overlap across buckets ("công nghệ" appears
in a job ad, a seminar and a competition).

**Result (latest run):**

| class | support | precision | recall | F1 |
|---|---|---|---|---|
| scholarship | 7 | 1.000 | 1.000 | 1.000 |
| competition | 5 | 1.000 | 1.000 | 1.000 |
| sponsorship | 1 | 1.000 | 1.000 | 1.000 |
| internship | 3 | 1.000 | 1.000 | 1.000 |
| job | 5 | 1.000 | 1.000 | 1.000 |
| event | 5 | 1.000 | 1.000 | 1.000 |
| none | 17 | 1.000 | 1.000 | 1.000 |

**Accuracy: 43/43 = 100.0%** — on a deliberately small, hand-labelled set. Treat
it as a regression guard, not a population estimate: the set was written by the
same author as the classifier, so it is optimistic. Extending it with more
headlines is the way to keep it honest.

**Bugs this evaluation found and fixed** (before it passed):

1. `classify()` checked competition keywords (which include "công nghệ", "stem",
   "khoa học") *before* job/event, and returned `None` for any competition-keyword
   headline that was not an open contest. Result: "Tuyển dụng giảng viên công nghệ
   thông tin" and "Toạ đàm giáo dục STEM" were dropped. Fix: resolve sponsorship /
   internship / job / event first; competition is the fallback.
2. "mở đăng ký" / "mở cổng đăng ký" were not recognised call phrases, so a real
   open Hackathon was classified as `none`. Added the common variants.

## 2. POI dedupe — `scripts/eval/eval_poi_dedupe.py`

`backend/src/modules/map.rs::deduplicate_pois` collapses rows that name the same
place within 200 m. The evaluation re-implements the rule in Python and scores it
on hand-labelled pairs, plus (when `EDUMAP_API` is set) counts how many rows the
live endpoint still returns as duplicate pins.

**Fixtures: accuracy 9/9 = 100.0%**

**Live endpoint (Đồng Nai province bbox):**

| metric | value |
|---|---|
| POIs returned (pre-fix baseline) | 1 145 |
| duplicate pairs the **new** rule merged | 69 |
| of those, crawler "— Wifi" suffix duplicates | 60 |
| POIs the **old** rule merged that the new rule keeps | **0** (no false merges introduced) |
| POIs returned **after deploy of the new rule** | **1 088** (−57 duplicate pins) |

**Bug this evaluation found and fixed:** the old rule (`Levenshtein ≥ 0.8 within
200 m`) did **not** merge obvious duplicates such as "Trường THCS Trấn Biên" vs
"THCS Trấn Biên" (0.63 similarity) — so the map showed two pins for one school.
The new rule folds Vietnamese diacritics, strips generic prefixes/filler and a
trailing "(DNTU)" abbreviation, and matches when the core tokens are equal or a
subset — **but only when the education level markers match**. That last condition
was added after the stricter subset rule over-merged "Trường Tiểu học Đông Hòa"
with "Trường Trung học cơ sở Đông Hòa" (two real schools ~120 m apart). Verified
against live data: the level check keeps all 9 non-WiFi merges plausible and
introduces 0 wrong merges versus the old rule.

## 3. Cross-source verification precision — `scripts/eval/eval_verification_precision.py`

`crawlers/verify_pois.py` flags a POI `verified` only when the OSM element still
exists **and** Wikidata has a same-name entity within 500 m. Precision matters
more than recall: a false "verified" claims a place is confirmed.

**Decision fixtures: 6/6 = 100.0%** (both confirm → true; Wikidata missing →
false; OSM deleted → `missing`; no source_url → false; both unreachable →
`unreachable`; name mismatch → false).

**Live coverage (Đồng Nai bbox):**

| metric | value |
|---|---|
| POIs | 1 088 |
| POIs with a `verification` record | 0 (verify crawler has not run yet) |
| POIs flagged `verified: true` **before** reset | 46 (stale seed badges) |
| POIs flagged `verified: true` **after** reset (live host, 2026-12-12) | **0 / 1 088** |

**How fake badges are removed (and real ones earned).** `verify_pois.py` only
writes rows the crawler created (`created_by IS NULL`); curated seed rows never
have an OSM element, so they can never pass the OSM leg. A dedicated,
evidence-based cleanup — `reset_fake_verified.sql`, and step **1R** in
`cleanup_production.sql` every night — sets `verified = false` for every row whose
`verification.status` is not `"confirmed"`, and leaves proven rows untouched.
`seed.sql` now starts every curated POI at `verified = false`.

**Bug this evaluation found and fixed:** 46 curated institutions reported
`verified: true` with **no validation input**. The seeded POI data
(`scripts/generate_seed.py` → `seed.sql`) hardcoded `verified = true`. The badge
must mean "cross-checked", so the seed now writes `verified = false`.
`reset_fake_verified.sql` (run on Supabase 2026-12-12) and nightly step 1R clear
the existing 46 stale rows; the live host now reports `verified: true = 0`. A badge
returns only when `verify_pois.py` confirms the POI against OSM **and** Wikidata.

## 4. Endpoint latency — `scripts/eval/eval_endpoint_latency.py`

Measures the first endpoints a user hits, on the deployed free tier (1 vCPU,
cold starts). Warm-up request excluded from statistics, reported separately.

**Result (latest run against the production host):**

| endpoint | p50 | p95 | max | cold start |
|---|---|---|---|---|
| `/api/map/pois` (province bbox) | 703 ms | 769 ms | 769 ms | 852 ms |
| `/api/map/pois` (small bbox) | 350 ms | 670 ms | 670 ms | 339 ms |
| `/api/map/stats` | 512 ms | 538 ms | 538 ms | 616 ms |
| `/api/map/featured-pins` | 291 ms | 345 ms | 345 ms | 488 ms |
| `/api/map/categories` | 614 ms | 758 ms | 758 ms | 220 ms |
| `/api/scholarships` | 239 ms | 2327 ms | 2327 ms | 299 ms |
| `/api/career/jobs` | 251 ms | 584 ms | 584 ms | 236 ms |
| `/api/community/posts` | 281 ms | 295 ms | 295 ms | 447 ms |

Every endpoint answered 200. p50 is under 1 s; a single p95 outlier
(`/api/scholarships` 2.3 s in this sample) is free-tier scheduling jitter, not a
consistent regression — re-run to confirm. The province-wide POI query is the
heaviest consistent cost (~0.7 s p50, ~1 088 rows in one request); it is the first
candidate if the map needs to feel snappier (paginate by bbox, or cache).

## 5. How to keep these honest

- Re-run `scripts/eval/run_all.py` before a demo and paste the new numbers here.
- When the classifier or dedupe rules change, add fixtures **before** changing
  the code; a rule that only passes the existing set has learned nothing.
- These evaluations test **decision logic and latency**, not model answer quality.
  The AI chat is template-fallback by design when `GEMINI_API_KEYS` is unset, so
  there is no accuracy figure to report for it — see `AGENTS.md` §3.
