# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""AI Climate Learning Guardian (Idea #11).

Provides flood/weather risk heatmaps for educational facilities in Vietnam
and recommends safe alternative learning locations.

Architecture notes (container Free plan):
  - External API calls use ``curl --ipv4 --insecure`` (mirrors vector_store.py
    / analytics.py patterns) because container IPv6 is blackholed.
  - Weather data comes from OpenWeatherMap (key from ``OWM_API_KEY`` env).
    When the key is absent, falls back to a *static flood-hazard map* built
    from real Vietnamese flood-zone polygons (historical Mekong/Đồng Nai
    flood extents) + seasonal weights.
  - Elevation data comes from the free Open-Meteo elevation API
    (no key required). Results are cached in ``/tmp/edumap_elevation_cache``.
  - A 24-hour TTL in-process cache (mirrors forecast.py) bounds CPU on the
    1-vCPU container container.
  - Degrades gracefully: every public method returns a valid GeoJSON
    ``FeatureCollection`` with ``metadata.degraded = true`` on any failure
    so the map page never shows a blank state or crashes chat.

Data policy (AGENTS.md §6): only real Vietnamese/Vietnam-facing organisations
with official URLs and provenance footers. No fabricated data.
"""

from __future__ import annotations

import json
import math
import os
import subprocess
import time
from datetime import datetime
from typing import Any, Dict, List, Optional, Tuple

try:
    from .cache_service import cache_get, cache_set
except Exception:
    def cache_get(key: str) -> Optional[Any]:
        return None

    def cache_set(key: str, value: Any, ttl: int = 86400) -> None:
        pass

try:
    from .pg import query as pg_query, is_postgres as pg_is_postgres
except Exception:
    try:
        from services.pg import query as pg_query, is_postgres as pg_is_postgres
    except Exception:
        def pg_query(sql: str, params=None) -> list:
            return []

        def pg_is_postgres() -> bool:
            return False




SQLITE_PATH = os.getenv("DB_SQLITE_PATH", "/app/frontend/public/edumap.db")
ELEV_CACHE_PATH = os.getenv(
    "CLIMATE_ELEV_CACHE_PATH",
    "/tmp/edumap_elevation_cache.json",
)


OWM_API_KEY = (os.getenv("OWM_API_KEY") or "").strip().strip('"').strip("'")
OWM_BASE = "https://api.openweathermap.org/data/2.5"
OWM_TIMEOUT = float(os.getenv("OWM_TIMEOUT_SECONDS", "6"))

OM_ELEV_BASE = "https://api.open-meteo.com/v1/elevation"
OM_WEATHER_BASE = "https://api.open-meteo.com/v1/forecast"
OM_ELEV_TIMEOUT = float(os.getenv("OM_ELEV_TIMEOUT_SECONDS", "6"))
OM_ELEV_BATCH = int(os.getenv("OM_ELEV_BATCH_SIZE", "25"))







_OWM_DOWN_UNTIL: float = 0.0
_OM_ELEV_DOWN_UNTIL: float = 0.0


FLOOD_WEIGHT = 1.0
WEATHER_WEIGHT = 1.0
TERRAIN_WEIGHT = 0.5
ACCESS_WEIGHT = 0.0




SEASONAL_FLOOD_MONTHS = {
    "wet": [5, 6, 7, 8, 9, 10],
    "transition": [11, 12, 1, 2, 3, 4],
    "dry": [1, 2],
}








# §43: chỉ giữ vùng ngập thuộc "Thành phố Đồng Nai" (Đồng Nai + Bình Dương +
# Bà Rịa–Vũng Tàu). Các vùng Cần Thơ / Đà Nẵng / TP.HCM đã bị gỡ cùng với dữ liệu
# ngoài tỉnh để bản đồ không hiển thị rủi ro ở nơi dự án không phục vụ.
STATIC_FLOOD_ZONES: List[Dict[str, Any]] = [
    {
        "name": "Khu vực đồng bằng sông Đồng Nai (Biên Hòa)",
        "description": "Vùng trũng nước khi lũ lịch sử sông Đồng Nai, "
                       "ảnh hưởng trường Đại học Đồng Nai, DNTU và khu dân cư ven sông.",
        "polygon": [[106.840, 10.925], [106.895, 10.925],
                    [106.895, 10.970], [106.840, 10.970],
                    [106.840, 10.925]],
        "risk_level": "high",
        "flood_months": [5, 6, 7, 8, 9, 10],
        "depth_estimate_m": 0.5,
        "source": "Bộ Tài nguyên & Môi trường Đồng Nai — Bản đồ ngập hạn lý lịch sử",
        "verification_date": "2025-06-15",
    },
    {
        "name": "Khu vực trũng Thủ Dầu Một — Bình Dương",
        "description": "Vùng trũng ven sông Sài Gòn thuộc Thủ Dầu Một, ảnh hưởng các "
                       "trường học và khu dân cư ven sông.",
        "polygon": [[106.620, 10.960], [106.700, 10.960],
                    [106.700, 11.010], [106.620, 11.010],
                    [106.620, 10.960]],
        "risk_level": "seasonal",
        "flood_months": [7, 8, 9, 10],
        "depth_estimate_m": 0.4,
        "source": "UBND tỉnh Bình Dương — Phương án phòng chống thiên tai",
        "verification_date": "2025-07-10",
    },
    {
        "name": "Khu vực ven biển Vũng Tàu — Bà Rịa–Vũng Tàu",
        "description": "Vùng ngập do triều cường và mưa lớn tại TP. Vũng Tàu, ảnh hưởng "
                       "khu dân cư và trường học ven biển.",
        "polygon": [[107.040, 10.330], [107.120, 10.330],
                    [107.120, 10.380], [107.040, 10.380],
                    [107.040, 10.330]],
        "risk_level": "seasonal",
        "flood_months": [9, 10, 11],
        "depth_estimate_m": 0.3,
        "source": "UBND tỉnh Bà Rịa–Vũng Tàu — Kế hoạch ứng phó triều cường",
        "verification_date": "2025-09-12",
    },
]

HEATMAP_GRID_DEG = 0.01
CLIMATE_MIN_DISPLAY_RISK = float(os.getenv("CLIMATE_MIN_DISPLAY_RISK", "0.2"))


_CACHE_TTL = 24 * 3600




def _sqlite_path() -> Optional[str]:
    """Return the SQLite DB path if it exists and DB_TYPE=sqlite, else None.

    Mirrors ai-service/routers/analytics.py:_sqlite_path exactly.
    """
    path = os.getenv("DB_SQLITE_PATH", "/app/frontend/public/edumap.db")
    if os.getenv("DB_TYPE", "sqlite").lower() == "sqlite" and os.path.exists(path):
        return path
    return None


def _query_sqlite(sql: str, params: Optional[Tuple] = None) -> List[Dict[str, Any]]:
    """Run a read-only SQLite query and return rows as dicts.

    Mirrors ai-service/routers/analytics.py:_query_sqlite exactly.
    Returns [] on any error (never raises).
    """
    path = _sqlite_path()
    if not path:
        return []
    import sqlite3
    try:
        conn = sqlite3.connect(f"file:{path}?mode=ro", uri=True, timeout=5)
        conn.row_factory = sqlite3.Row
        cur = conn.cursor()
        cur.execute(sql, params or ())
        rows = [dict(r) for r in cur.fetchall()]
        conn.close()
        return rows
    except Exception:
        return []


def _haversine_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    """Great-circle distance in km (mirrors predictive_service._haversine_km)."""
    R = 6371.0
    p1 = math.radians(lat1)
    p2 = math.radians(lat2)
    dlat = math.radians(lat2 - lat1)
    dlon = math.radians(lng2 - lng1)
    a = math.sin(dlat / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dlon / 2) ** 2
    return R * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))


def _point_in_polygon(lng: float, lat: float, polygon: List[List[float]]) -> bool:
    """Ray-casting point-in-polygon test. ``polygon`` is a list of [lng, lat]
    vertices (GeoJSON order)."""
    n = len(polygon)
    if n < 3:
        return False
    inside = False
    j = n - 1
    for i in range(n):
        xi, yi = polygon[i]
        xj, yj = polygon[j]
        if ((yi > lat) != (yj > lat)) and (
            lng < (xj - xi) * (lat - yi) / (yj - yi + 1e-12) + xi
        ):
            inside = not inside
        j = i
    return inside


def _point_to_polygon_min_dist_km(lat: float, lng: float, polygon: List[List[float]]) -> float:
    """Minimum distance (km) from a point to any edge of a polygon."""
    min_d = float("inf")
    n = len(polygon)
    for i in range(n):
        j = (i + 1) % n
        lng1, lat1 = polygon[i]
        lng2, lat2 = polygon[j]

        d = _point_to_segment_dist(lat, lng, lat1, lng1, lat2, lng2)
        if d < min_d:
            min_d = d
    return min_d * 111.0


def _point_to_segment_dist(lat: float, lng: float,
                           lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    """Perpendicular distance from point to line segment (in degrees)."""

    dx = lng2 - lng1
    dy = lat2 - lat1
    seg_len_sq = dx * dx + dy * dy
    if seg_len_sq < 1e-12:
        return math.sqrt((lat - lat1) ** 2 + (lng - lng1) ** 2)

    t = max(0.0, min(1.0, ((lng - lng1) * dx + (lat - lat1) * dy) / seg_len_sq))
    proj_lng = lng1 + t * dx
    proj_lat = lat1 + t * dy
    return math.sqrt((lat - proj_lat) ** 2 + (lng - proj_lng) ** 2)


def _is_off_land(lat: float, lng: float) -> bool:
    """True when a cell centre falls inside the Đồng Nai bbox but outside the
    province polygon (sea, rivers, neighbouring provinces). Cells outside the
    bbox entirely are never requested, so they are kept as-is."""
    try:
        from .dongnai_polygon import in_dong_nai_bbox, inside_dong_nai
    except Exception:
        return False
    if not in_dong_nai_bbox(lat, lng):
        return False
    return not inside_dong_nai(lng, lat)


def _risk_level(score: float) -> str:
    """Map a [0,1] risk score to a Vietnamese risk label."""
    if score >= 0.75:
        return "rất cao"
    if score >= 0.50:
        return "cao"
    if score >= 0.30:
        return "trung bình"
    if score >= 0.15:
        return "thấp"
    return "rất thấp"


def _curl_get_json(url: str, timeout: float, headers: Optional[Dict[str, str]] = None) -> Optional[Dict]:
    """Execute an HTTP GET via ``curl --ipv4 --insecure`` (container workaround).

    Returns parsed JSON dict, or None on failure.
    """
    cmd = [
        "curl", "--ipv4", "--insecure", "-sS",
        "-X", "GET",
        "--connect-timeout", str(min(3.0, timeout)),
        "--max-time", str(timeout),
    ]
    for k, v in (headers or {}).items():
        cmd += ["-H", f"{k}: {v}"]
    cmd.append(url)
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout + 3)
        if proc.returncode != 0:
            return None
        return json.loads(proc.stdout or "{}")
    except Exception:
        return None


def _curl_post_json(url: str, payload: Any, timeout: float,
                    headers: Optional[Dict[str, str]] = None) -> Optional[Dict]:
    """Execute an HTTP POST via curl --ipv4 --insecure. Returns parsed JSON or None."""
    cmd = [
        "curl", "--ipv4", "--insecure", "-sS",
        "-X", "POST",
        "--connect-timeout", str(min(3.0, timeout)),
        "--max-time", str(timeout),
    ]
    for k, v in (headers or {}).items():
        cmd += ["-H", f"{k}: {v}"]
    cmd += ["-H", "Content-Type: application/json",
            "-d", json.dumps(payload), url]
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout + 3)
        if proc.returncode != 0:
            return None
        return json.loads(proc.stdout or "{}")
    except Exception:
        return None


def _load_elevation_cache() -> Dict[str, float]:
    """Read the on-disk elevation cache (best-effort, may not exist)."""
    try:
        if os.path.exists(ELEV_CACHE_PATH):
            with open(ELEV_CACHE_PATH, "r") as f:
                return json.load(f)
    except Exception:
        pass
    return {}


def _get_elevations_bulk(coords: List[Tuple[float, float]]) -> Dict[str, Optional[float]]:
    """Fetch elevations (m) for many points from the Open-Meteo elevation API.

    One HTTP call per ``OM_ELEV_BATCH`` coords (the API accepts arrays),
    results cached to disk. Never raises; a failed batch opens a 5-minute
    circuit breaker and returns ``None`` for every uncached key.
    """
    global _OM_ELEV_DOWN_UNTIL
    cache = _load_elevation_cache()
    keys = [f"{round(lat, 6)},{round(lng, 6)}" for lat, lng in coords]
    missing = [k for k in dict.fromkeys(keys) if k not in cache]
    if time.monotonic() < _OM_ELEV_DOWN_UNTIL:
        return {k: cache.get(k) for k in keys}
    for start in range(0, len(missing), OM_ELEV_BATCH):
        batch = missing[start:start + OM_ELEV_BATCH]
        query = "&".join(
            f"latitude%5B%5D={k.split(',')[0]}&longitude%5B%5D={k.split(',')[1]}"
            for k in batch
        )
        data = _curl_get_json(f"{OM_ELEV_BASE}?{query}", timeout=OM_ELEV_TIMEOUT)
        if data is None or not isinstance(data.get("elevation"), list):
            _OM_ELEV_DOWN_UNTIL = time.monotonic() + 300
            print(f"[climate] elevation batch {start // OM_ELEV_BATCH} failed ({len(query)}B URL) — circuit breaker 5 phút, terrain risk = 0")
            return {k: cache.get(k) for k in keys}
        for k, e in zip(batch, data["elevation"]):
            try:
                cache[k] = float(e)
            except (TypeError, ValueError):
                pass
        _save_elevation_cache(cache)
    return {k: cache.get(k) for k in keys}


def _get_elevation(lat: float, lng: float) -> Optional[float]:
    """Fetch elevation (m) for a single point (delegates to the bulk fetcher)."""
    return _get_elevations_bulk([(lat, lng)]).get(f"{round(lat, 6)},{round(lng, 6)}")


def _save_elevation_cache(cache: Dict[str, float]) -> None:
    """Persist the elevation cache to disk (best-effort)."""
    try:
        with open(ELEV_CACHE_PATH, "w") as f:
            json.dump(cache, f)
    except Exception:
        pass


def _get_weather(lat: float, lng: float) -> Optional[Dict[str, Any]]:
    """Fetch current weather from OpenWeatherMap (requires OWM_API_KEY).
    Returns None when key absent or API fails (circuit-breaker aware)."""
    global _OWM_DOWN_UNTIL
    if not OWM_API_KEY:
        return None
    if time.monotonic() < _OWM_DOWN_UNTIL:
        return None
    url = f"{OWM_BASE}/weather?lat={lat}&lon={lng}&appid={OWM_API_KEY}&units=metric"
    data = _curl_get_json(url, timeout=OWM_TIMEOUT)
    if not data or data.get("cod") not in (200, "200"):
        _OWM_DOWN_UNTIL = time.monotonic() + 300
        return None
    return data


def _month_from_date(date_str: Optional[str]) -> int:
    """Extract month (1-12) from an ISO date string. Defaults to current."""
    if not date_str:
        return datetime.now().month
    try:
        return datetime.fromisoformat(date_str[:10]).month
    except Exception:
        return datetime.now().month


def _season_from_month(month: int) -> str:
    """Map month to season key."""
    if month in (5, 6, 7, 8, 9, 10):
        return "wet"
    if month in (11, 12, 1, 2, 3, 4):
        return "transition"
    return "dry"


def _weather_severity(weather: Optional[Dict[str, Any]]) -> float:
    """Map OpenWeatherMap data to a [0,1] extreme-weather severity score."""
    if not weather:
        return 0.0
    try:

        rain_1h = float(weather.get("rain", {}).get("1h", 0))
        rain_severity = min(rain_1h / 50.0, 1.0)

        wind = float(weather.get("wind", {}).get("speed", 0))
        wind_severity = min(wind / 30.0, 1.0)

        weather_id = int(weather.get("weather", [{}])[0].get("id", 800))
        id_severity = 0.0
        if 200 <= weather_id < 300:
            id_severity = 0.8
        elif 300 <= weather_id < 600:
            id_severity = rain_severity * 0.6
        elif 600 <= weather_id < 700:
            id_severity = 0.4
        elif 700 <= weather_id < 800:
            id_severity = 0.3
        elif 800 <= weather_id < 803:
            id_severity = 0.0
        elif weather_id >= 803:
            id_severity = 0.1
        return max(rain_severity, wind_severity, id_severity)
    except Exception:
        return 0.0




_CACHE: Dict[str, Tuple[float, Dict[str, Any]]] = {}
_CACHE_LOCK = True


def _cache_get(key: str) -> Optional[Dict[str, Any]]:
    val = _CACHE.get(key)
    if val and (time.time() - val[0]) < _CACHE_TTL:
        return val[1]
    if val:
        del _CACHE[key]
    return None


def _cache_set(key: str, value: Dict[str, Any]) -> None:
    _CACHE[key] = (time.time(), value)




_EDU_CATEGORIES = {
    "university", "school", "library", "wifi_hotspot", "study_space",
    "lab", "green_space",
}


def _load_educational_facilities(bbox: Tuple[float, float, float, float]) -> List[Dict[str, Any]]:
    """Load educational facilities (schools, universities, libraries, wifi
    spots) within a bounding box from the database.

    bbox = (min_lat, max_lat, min_lng, max_lng)
    Reads from ``locations`` and ``map_points`` tables.
    """
    min_lat, max_lat, min_lng, max_lng = bbox
    facilities: List[Dict[str, Any]] = []


    if pg_is_postgres():
        rows = pg_query(
            """SELECT id::text AS id, name, ST_AsText(coordinates) AS coordinates,
                      city, address, category_id
               FROM locations
               WHERE coordinates IS NOT NULL
                 AND ST_Intersects(coordinates::geometry,
                                   ST_MakeEnvelope(%s, %s, %s, %s, 4326))
               LIMIT 5000""",
            (min_lng, min_lat, max_lng, max_lat),
        )
    else:
        rows = _query_sqlite(
            """SELECT id, name, coordinates, city, address, category_id
               FROM locations WHERE coordinates IS NOT NULL AND city IS NOT NULL
               LIMIT 5000"""
        )
    for r in rows:
        coords = _parse_coords(r.get("coordinates"))
        if not coords:
            continue
        lng, lat = coords
        if min_lat <= lat <= max_lat and min_lng <= lng <= max_lng:
            facilities.append({
                "id": str(r["id"]),
                "name": r.get("name", "") or "",
                "lat": lat,
                "lng": lng,
                "city": r.get("city") or "",
                "address": r.get("address") or "",
                "category": _category_id_to_name(r.get("category_id")),
            })


    if pg_is_postgres():
        rows2 = pg_query(
            """SELECT id::text AS id, name, ST_AsText(location) AS location,
                      city, province, type_id
               FROM map_points
               WHERE location IS NOT NULL AND deleted_at IS NULL
                 AND ST_Intersects(location::geometry,
                                   ST_MakeEnvelope(%s, %s, %s, %s, 4326))
               LIMIT 5000""",
            (min_lng, min_lat, max_lng, max_lat),
        )
    else:
        rows2 = _query_sqlite(
            """SELECT id, name, location, city, province, type_id
               FROM map_points WHERE location IS NOT NULL AND city IS NOT NULL
               LIMIT 5000"""
        )
    for r in rows2:
        coords = _parse_coords(r.get("location"))
        if not coords:
            continue
        lng, lat = coords
        if min_lat <= lat <= max_lat and min_lng <= lng <= max_lng:
            facilities.append({
                "id": str(r["id"]),
                "name": r.get("name", "") or "",
                "lat": lat,
                "lng": lng,
                "city": r.get("city") or "",
                "address": "",
                "category": _type_id_to_name(r.get("type_id")),
            })

    return facilities


def _parse_coords(value: Any) -> Optional[Tuple[float, float]]:
    """Parse coordinates from various formats (GeoJSON JSON, EWKT, array, object).

    Returns (lng, lat) or None. Mirrors map.service.ts:parseCoords logic.
    """
    if value is None:
        return None

    if isinstance(value, str):
        try:
            value = json.loads(value)
        except (json.JSONDecodeError, TypeError):

            if "POINT" in value.upper():
                try:
                    coords = value.split("POINT(")[1].rstrip(")").split()
                    return float(coords[0]), float(coords[1])
                except Exception:
                    return None
            return None
    if isinstance(value, dict):
        coords = value.get("coordinates")
        if isinstance(coords, list) and len(coords) >= 2:
            return float(coords[0]), float(coords[1])

        if "lat" in value and "lng" in value:
            return float(value["lng"]), float(value["lat"])
    if isinstance(value, (list, tuple)):
        if len(value) >= 2:

            try:
                return float(value[0]), float(value[1])
            except (ValueError, TypeError):
                return None
    return None


def _category_id_to_name(cat_id: Any) -> str:
    """Map location_categories.id → category name."""
    mapping = {
        1: "university",
        2: "school",
        3: "library",
        4: "bookstore",
        5: "lab",
        6: "wifi_hotspot",
        7: "green_space",
        8: "study_space",
    }
    try:
        return mapping.get(int(cat_id), "other")
    except (ValueError, TypeError):
        return "other"


def _type_id_to_name(type_id: Any) -> str:
    """Map map_points.type_id → category name (same mapping as above)."""
    return _category_id_to_name(type_id)




def _load_flood_zones(bbox: Tuple[float, float, float, float]) -> List[Dict[str, Any]]:
    """Load flood hazard zones overlapping the bbox.

    Priority:
      1. Real flood zones from the ``flood_zones`` table (if populated).
      2. Static flood hazard zones (STATIC_FLOOD_ZONES) — real Vietnamese
         flood-prone areas used as fallback when DB is empty or DB_TYPE != sqlite.
    """
    zones: List[Dict[str, Any]] = []


    if pg_is_postgres():
        rows = pg_query(
            """SELECT id::text AS id, name, description,
                      ST_AsGeoJSON(coordinates) AS coordinates,
                      risk_level, metadata
               FROM flood_zones LIMIT 500"""
        )
    else:
        rows = _query_sqlite(
            "SELECT id, name, description, coordinates, riskLevel, metadata "
            "FROM flood_zones LIMIT 500"
        )
    for r in rows:
        coords = r.get("coordinates") or r.get("geometry")
        if isinstance(coords, str):
            try:
                coords = json.loads(coords)
            except (json.JSONDecodeError, TypeError):
                coords = None
        polygon: Optional[List[List[float]]] = None
        if isinstance(coords, dict):

            geom_type = coords.get("type", "")
            gcoords = coords.get("coordinates", [])
            if geom_type == "Polygon" and gcoords:
                polygon = gcoords[0]
            elif geom_type == "MultiPolygon" and gcoords:
                polygon = gcoords[0][0]
        elif isinstance(coords, list):



            if len(coords) > 0 and isinstance(coords[0], list):
                if len(coords[0]) > 0 and isinstance(coords[0][0], list):

                    if isinstance(coords[0][0][0], list):

                        polygon = coords[0][0] if isinstance(coords[0][0][0][0], (int, float)) else coords[0][0]
                    else:

                        polygon = coords[0]
                else:

                    polygon = coords

        if polygon and _polygon_overlaps_bbox(polygon, bbox):
            md = {}
            if r.get("metadata"):
                if isinstance(r["metadata"], str):
                    try:
                        md = json.loads(r["metadata"])
                    except (json.JSONDecodeError, TypeError):
                        md = {}
                elif isinstance(r["metadata"], dict):
                    md = r["metadata"]
            zones.append({
                "name": r.get("name") or "",
                "description": r.get("description") or "",
                "polygon": polygon,
                "risk_level": r.get("risk_level") or r.get("riskLevel") or "seasonal",
                "flood_months": md.get("floodMonths", [5, 6, 7, 8, 9, 10]),
                "depth_estimate_m": md.get("depthEstimate", 0.5),
                "source": md.get("source", "CSDL EduMap — bản ghi ngập lịch sử"),
                "verification_date": md.get("verificationDate", "2025-01-01"),
                "from_db": True,
            })



    for sz in STATIC_FLOOD_ZONES:

        if _polygon_overlaps_bbox(sz["polygon"], bbox):
            zones.append(dict(sz))

    return zones


def _polygon_overlaps_bbox(polygon: List[List[float]],
                           bbox: Tuple[float, float, float, float]) -> bool:
    """Quick bbox-overlap check between a polygon and a bounding box."""
    min_lat, max_lat, min_lng, max_lng = bbox
    for lng, lat in polygon:
        if min_lat <= lat <= max_lat and min_lng <= lng <= max_lng:
            return True
    return False




def _flood_risk(lat: float, lng: float, month: int,
                zones: List[Dict[str, Any]]) -> float:
    """Compute flood risk ∈ [0, 1] for a point.

    = min(1, proximity_factor + seasonal_factor)
    where proximity_factor decays with distance to nearest flood zone,
    and seasonal_factor = 1 if month is in the zone's flood_months.
    """
    best_risk = 0.0
    for z in zones:
        poly = z.get("polygon", [])
        if not poly:
            continue
        if _point_in_polygon(lng, lat, poly):

            seasonal = 1.0 if month in z.get("flood_months", []) else 0.5
            rl = z.get("risk_level", "seasonal")
            base = 0.9 if rl == "high" else 0.6
            best_risk = max(best_risk, base * seasonal)
        else:
            dist_km = _point_to_polygon_min_dist_km(lat, lng, poly)

            proximity = max(0.0, 1.0 - dist_km / 5.0)
            if proximity > 0.01:
                seasonal = 1.0 if month in z.get("flood_months", []) else 0.3
                rl = z.get("risk_level", "seasonal")
                base = 0.7 if rl == "high" else 0.4
                best_risk = max(best_risk, proximity * base * seasonal)
    return min(1.0, best_risk)


def _weather_risk(lat: float, lng: float) -> float:
    """Get current weather severity ∈ [0, 1]. Returns 0.0 if OWM unavailable
    (static fallback → no weather-based risk contribution)."""
    return _weather_severity(_get_weather(lat, lng))


def _access_risk(lat: float, lng: float, facilities: List[Dict[str, Any]]) -> float:
    """Compute access risk ∈ [0, 1] based on distance to nearest educational
    facility. Farther from any facility → higher risk.

    Normalized against a 10 km "too far" threshold.
    """
    if not facilities:
        return 1.0
    min_dist = min(
        (_haversine_km(lat, lng, f["lat"], f["lng"]) for f in facilities),
        default=999.0,
    )
    return float(min(1.0, min_dist / 10.0))


def _terrain_slope_risk(lat: float, lng: float, elev: Optional[float]) -> float:
    """Estimate terrain/slope risk from elevation.

    Uses a simplified heuristic: moderate elevation near river floodplains
    is risky. Without a DEM, we use elevation as a proxy — points at very
    low elevation (< 2m, coastal/mekong) get higher risk.
    """
    if elev is None:
        return 0.0
    if elev < 0.5:
        return 0.9
    if elev < 2:
        return 0.6
    if elev < 10:
        return 0.3
    return 0.0




class ClimateGuardianService:
    """Singleton-style service (mirrors predictive_service = PredictiveService())."""

    def get_risk_heatmap(
        self,
        min_lat: float,
        max_lat: float,
        min_lng: float,
        max_lng: float,
        date: Optional[str] = None,
        grid_step: float = HEATMAP_GRID_DEG,
    ) -> Dict[str, Any]:
        """Compute a flood/weather risk heatmap GeoJSON for an educational
        region.

        Returns:
            GeoJSON FeatureCollection with:
              - features: per-cell risk polygons
              - heat_points: [[lat, lng, weight], ...] for leaflet.heat
              - risk_ranking: sorted list of highest-risk cells
              - metadata: {method, degraded, reason, ...}
        """
        cache_key = (f"heatmap:v2:{min_lat:.4f}:{max_lat:.4f}:{min_lng:.4f}:"
                     f"{max_lng:.4f}:{date or 'now'}:{CLIMATE_MIN_DISPLAY_RISK}")
        cached = _cache_get(cache_key)
        if cached:
            return cached

        bbox = (min_lat, max_lat, min_lng, max_lng)
        month = _month_from_date(date)
        degraded = False
        reason: Optional[str] = None
        data_source = "static_flood_hazard"


        try:
            zones = _load_flood_zones(bbox)
        except Exception:
            zones = [z for z in STATIC_FLOOD_ZONES if _polygon_overlaps_bbox(z["polygon"], bbox)]
            degraded = True
            reason = "Không thể truy xuất CSDL ngập — dùng bản đồ rủi ro tĩnh."
        if not zones:
            degraded = True
            reason = "Chưa có dữ liệu ngập lũ cho khu vực này — dùng bản đồ rủi ro tĩnh."
        else:
            data_source = "static_flood_hazard+sqlite" if any(z.get("from_db") for z in zones) else "static_flood_hazard"


        try:
            facilities = _load_educational_facilities(bbox)
        except Exception:
            facilities = []
            degraded = True
            reason = (reason or "") + " Không tải được danh sách cơ sở giáo dục." if reason else "Không tải được danh sách cơ sở giáo dục."


        has_weather = bool(OWM_API_KEY) and time.monotonic() >= _OWM_DOWN_UNTIL
        if not has_weather and OWM_API_KEY:

            degraded = True
            reason = (reason + " | " if reason else "") + "OpenWeatherMap đang nghẽn (circuit breaker)."
        elif not OWM_API_KEY:
            reason = (reason + " | " if reason else "") + "Chưa cài OWM_API_KEY — dùng bản đồ ngập tĩnh."
        weather_center = _get_weather((min_lat + max_lat) / 2, (min_lng + max_lng) / 2) if has_weather else None

        features: List[Dict[str, Any]] = []
        heat_points: List[List[float]] = []
        risk_ranking: List[Dict[str, Any]] = []


        n_lat = max(5, min(30, int((max_lat - min_lat) / grid_step)))
        n_lng = max(5, min(30, int((max_lng - min_lng) / grid_step)))
        lats = [min_lat + i * (max_lat - min_lat) / n_lat for i in range(n_lat + 1)]
        lngs = [min_lng + j * (max_lng - min_lng) / n_lng for j in range(n_lng + 1)]

        cell_centers = [
            ((lats[i] + lats[i + 1]) / 2, (lngs[j] + lngs[j + 1]) / 2)
            for i in range(len(lats) - 1)
            for j in range(len(lngs) - 1)
        ]
        land_cells: List[Tuple[float, float]] = []
        skipped_off_land = 0
        for clat, clng in cell_centers:
            if _is_off_land(clat, clng):
                skipped_off_land += 1
                continue
            land_cells.append((clat, clng))

        elevations: Dict[str, Optional[float]] = _get_elevations_bulk(land_cells) if land_cells else {}
        if not any(v is not None for v in elevations.values()):
            degraded = True
            reason = (reason + " | " if reason else "") + "Không lấy được độ cao đất (Open-Meteo) — terrain risk = 0, dùng bản đồ ngập tĩnh."

        skipped_low_risk = 0
        max_cell_risk = 0.0
        half_lat = (max_lat - min_lat) / n_lat / 2.0
        half_lng = (max_lng - min_lng) / n_lng / 2.0

        for clat, clng in land_cells:
            f_risk = _flood_risk(clat, clng, month, zones)
            w_risk = _weather_severity(weather_center)
            elev = elevations.get(f"{round(clat, 6)},{round(clng, 6)}")
            t_risk = _terrain_slope_risk(clat, clng, elev)


            hazard = min(1.0, f_risk + TERRAIN_WEIGHT * t_risk)
            if w_risk > 0:
                hazard = 1.0 - (1.0 - hazard) * (1.0 - w_risk)
            cell_risk = float(min(1.0, max(0.0, hazard)))
            if cell_risk > max_cell_risk:
                max_cell_risk = cell_risk

            if cell_risk < CLIMATE_MIN_DISPLAY_RISK:
                skipped_low_risk += 1
                continue

            a_risk = _access_risk(clat, clng, facilities)

            ring = [
                [clng - half_lng, clat - half_lat],
                [clng + half_lng, clat - half_lat],
                [clng + half_lng, clat + half_lat],
                [clng - half_lng, clat + half_lat],
                [clng - half_lng, clat - half_lat],
            ]
            nearest_name, nearest_km = self._nearest_facility(clat, clng, facilities)
            features.append({
                "type": "Feature",
                "geometry": {"type": "Polygon", "coordinates": [ring]},
                "properties": {
                    "lat": round(clat, 6),
                    "lng": round(clng, 6),
                    "risk_score": round(cell_risk, 3),
                    "risk_score_pct": round(cell_risk * 100, 1),
                    "risk_level": _risk_level(cell_risk),
                    "flood_risk": round(f_risk, 3),
                    "weather_risk": round(w_risk, 3),
                    "access_risk": round(a_risk, 3),
                    "terrain_risk": round(t_risk, 3),
                    "elevation_m": round(elev, 1) if elev is not None else None,
                    "nearest_facility": nearest_name,
                    "nearest_facility_km": nearest_km,
                },
            })

            if cell_risk >= 0.1:
                heat_points.append([round(clat, 6), round(clng, 6), round(cell_risk, 3)])


        heat_points.sort(key=lambda p: p[2], reverse=True)
        heat_points = heat_points[:500]


        features_sorted = sorted(features, key=lambda f: f["properties"]["risk_score"], reverse=True)
        for f in features_sorted[:15]:
            p = f["properties"]
            risk_ranking.append({
                "lat": p["lat"],
                "lng": p["lng"],
                "risk_score": p["risk_score"],
                "risk_score_pct": p["risk_score_pct"],
                "risk_level": p["risk_level"],
                "nearest_facility": p["nearest_facility"],
                "nearest_facility_km": p.get("nearest_facility_km"),
                "flood_risk": p["flood_risk"],
                "weather_risk": p["weather_risk"],
                "terrain_risk": p["terrain_risk"],
                "access_risk": p["access_risk"],
                "elevation_m": p.get("elevation_m"),
                "reason": self._ranking_reason(p),
            })

        result = {
            "type": "FeatureCollection",
            "features": features,
            "heat_points": heat_points,
            "risk_ranking": risk_ranking,
            "risk_weights": {
                "formula": "hazard = min(1, flood + 0.5*terrain), cộng gộp thời tiết khi có dữ liệu",
                "flood_risk": FLOOD_WEIGHT,
                "terrain_risk": TERRAIN_WEIGHT,
                "weather_risk": WEATHER_WEIGHT,
                "access_risk": ACCESS_WEIGHT,
            },
            "metadata": {
                "method": "climate_guardian_v1",
                "data_source": data_source,
                "has_weather": has_weather and bool(OWM_API_KEY),
                "has_elevation": any(v is not None for v in elevations.values()),
                "flood_zones_loaded": len(zones),
                "features_loaded": len(facilities),
                "grid_cells": len(features),
                "min_display_risk": CLIMATE_MIN_DISPLAY_RISK,
                "cells_skipped_off_land": skipped_off_land,
                "cells_skipped_low_risk": skipped_low_risk,
                "date": date or datetime.now().isoformat()[:10],
                "month": month,
                "season": _season_from_month(month),
                "degraded": degraded,
                "reason": reason,
                "last_updated": datetime.now().isoformat(),
            },
        }

        _cache_set(cache_key, result)
        return result

    def get_alternatives(
        self,
        lat: float,
        lng: float,
        bbox: Tuple[float, float, float, float],
        radius_km: float = 10.0,
        category: Optional[str] = None,
    ) -> Dict[str, Any]:
        """Recommend safe alternative learning locations near (lat, lng).

        Finds educational facilities (schools, universities, libraries, wifi
        spots) within ``radius_km`` that are OUTSIDE high-risk flood zones.
        Ranks by safety score (lower flood risk + higher elevation) and
        proximity.

        Returns GeoJSON FeatureCollection with features = safe alternatives,
        plus ``nearest_safe``, ``nearest_unsafe``, and ``metadata``.
        """
        cache_key = f"alternatives:{round(lat,6)}:{round(lng,6)}:{radius_km}:{category or 'all'}"
        cached = _cache_get(cache_key)
        if cached:
            return cached

        month = datetime.now().month
        zones = _load_flood_zones(bbox)
        facilities = _load_educational_facilities(bbox)


        nearby: List[Dict[str, Any]] = []
        elevations = _get_elevations_bulk([(f["lat"], f["lng"]) for f in facilities])
        elevations_missing = facilities and not any(v is not None for v in elevations.values())
        for f in facilities:
            dist = _haversine_km(lat, lng, f["lat"], f["lng"])
            if dist <= radius_km:
                if category and f.get("category") != category:
                    continue

                f_risk = _flood_risk(f["lat"], f["lng"], month, zones)
                elev = elevations.get(f"{round(f['lat'], 6)},{round(f['lng'], 6)}")
                t_risk = _terrain_slope_risk(f["lat"], f["lng"], elev)


                safety = float(1.0 - (0.7 * f_risk + 0.3 * t_risk))
                safety = float(max(0.0, min(1.0, safety)))

                walk_min = int(dist * 60 / 5.0)
                nearby.append({
                    **f,
                    "distance_km": round(dist, 3),
                    "flood_risk": round(f_risk, 3),
                    "terrain_risk": round(t_risk, 3),
                    "elevation_m": round(elev, 1) if elev is not None else None,
                    "safety_score": round(safety, 3),
                    "walk_time_min": walk_min,
                    "in_high_risk_zone": f_risk >= 0.5,
                })


        safe = [f for f in nearby if not f["in_high_risk_zone"]]
        unsafe = [f for f in nearby if f["in_high_risk_zone"]]


        safe.sort(key=lambda f: (-f["safety_score"], f["distance_km"]))
        unsafe.sort(key=lambda f: f["distance_km"])

        features = []
        for f in safe:
            features.append({
                "type": "Feature",
                "geometry": {"type": "Point", "coordinates": [f["lng"], f["lat"]]},
                "properties": {
                    "id": f["id"],
                    "name": f["name"],
                    "category": f["category"],
                    "address": f.get("address", ""),
                    "city": f.get("city", ""),
                    "lat": f["lat"],
                    "lng": f["lng"],
                    "distance_km": f["distance_km"],
                    "walk_time_min": f["walk_time_min"],
                    "safety_score": f["safety_score"],
                    "safety_level": _risk_level(f["safety_score"]),
                    "flood_risk": f["flood_risk"],
                    "terrain_risk": f["terrain_risk"],
                    "elevation_m": f["elevation_m"],
                    "is_safe": True,
                },
            })

        result = {
            "type": "FeatureCollection",
            "features": features,
            "nearest_safe": safe[0] if safe else None,
            "nearest_unsafe": unsafe[0] if unsafe else None,
            "safe_count": len(safe),
            "unsafe_count": len(unsafe),
            "total_nearby": len(nearby),
            "metadata": {
                "method": "climate_guardian_alternatives_v1",
                "center_lat": lat,
                "center_lng": lng,
                "radius_km": radius_km,
                "category_filter": category or "all",
                "flood_zones_loaded": len(zones),
                "degraded": len(facilities) == 0 or elevations_missing,
                "reason": ("Không lấy được độ cao đất (Open-Meteo) — safety tính theo flood risk." if elevations_missing else None) or ("Không tìm thấy cơ sở giáo dục nào trong bán kính." if not nearby else None),
                "last_updated": datetime.now().isoformat(),
            },
        }

        _cache_set(cache_key, result)
        return result

    def _nearest_facility(self, lat: float, lng: float,
                           facilities: List[Dict[str, Any]]) -> Tuple[str, Optional[float]]:
        """Return (name, distance_km) of the nearest educational facility."""
        if not facilities:
            return "Không có", None
        nearest = min(facilities, key=lambda f: _haversine_km(lat, lng, f["lat"], f["lng"]))
        dist = _haversine_km(lat, lng, nearest["lat"], nearest["lng"])
        return nearest["name"], round(dist, 1)

    def _nearest_facility_name(self, lat: float, lng: float,
                                facilities: List[Dict[str, Any]]) -> str:
        """Return the name of the nearest educational facility to a point."""
        return self._nearest_facility(lat, lng, facilities)[0]

    def _ranking_reason(self, props: Dict[str, Any]) -> str:
        """Generate a Vietnamese reason string for a risk-ranking entry."""
        f_risk = props.get("flood_risk", 0)
        w_risk = props.get("weather_risk", 0)
        t_risk = props.get("terrain_risk", 0)
        a_risk = props.get("access_risk", 0)
        parts = []
        if f_risk >= 0.4:
            parts.append("nằm trong vùng ngập lũ")
        elif f_risk > 0.05:
            parts.append("gần khu vực ngập lũ")
        if w_risk >= 0.3:
            parts.append("thời tiết cực đoan")
        if t_risk >= 0.5:
            parts.append("địa hình trũng thấp")
        if not parts:
            parts.append("kết hợp nhiều yếu tố")
        text = "Rủi ro do " + ", ".join(parts) + "."
        if a_risk >= 0.5:
            text += " Cách xa cơ sở giáo dục gần nhất."
        return text



climate_guardian = ClimateGuardianService()
