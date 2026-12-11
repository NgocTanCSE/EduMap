#!/bin/bash

# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

set -u
cd "$(dirname "$0")/.."


set -a; . ./.env 2>/dev/null || . /app/.env 2>/dev/null; set +a


export DB_TYPE="${DB_TYPE:-postgres}"




export EDUMAP_CRAWL_YEAR="${EDUMAP_CRAWL_YEAR:-$(date -u +%Y)}"

ARGS=()
if [ -n "${CRAWL_BBOX:-}" ]; then ARGS+=(--bbox $CRAWL_BBOX); fi
if [ "${CRAWL_DRY_RUN:-0}" = "1" ]; then ARGS+=(--dry-run); fi

echo "[$(date '+%Y-%m-%d %H:%M:%S')] Tavily POI upsert start (bbox=${CRAWL_BBOX:-full-VN})"
python3 scripts/crawl_pois_vietnam.py "${ARGS[@]}"

echo "[$(date '+%Y-%m-%d %H:%M:%S')] verify POI (OSM API + Wikidata)"
python3 crawlers/verify_pois.py --limit "${VERIFY_MAX_PER_RUN:-150}" \
  || echo "[$(date '+%H:%M')] verify POI FAILED (skipped, continue)"
