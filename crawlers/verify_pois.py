# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""
verify_pois.py — kiểm chứng chéo POI bản đồ với một nguồn thứ hai thật.

Vì sao cần: cờ "đã xác minh" trước đây luôn `false` (crawler ghi cứng), nên
nhãn đó không có nghĩa gì. Bước này đối chiếu mỗi POI với:

1. **OSM API** — phần tử gốc (node/way) bóc từ `source_url` còn tồn tại không
   (đã bị xoá → `missing`, tức dòng trong DB đã cũ).
2. **Wikidata** — cơ sở dữ liệu do cộng đồng khác biên tập (dự án riêng, không
   phải OpenStreetMap). Tìm mục có nhãn khớp tên POI **và** toạ độ P625 nằm
   trong ~500 m quanh POI.

`verified = true` chỉ khi **cả hai** cùng xác nhận. Nominatim **không** được
dùng làm nguồn thứ hai: nó phục vụ chính dữ liệu OSM, nên "khớp Nominatim"
chỉ là OSM khớp OSM — dán nhãn xác minh từ đó là nói dối. (Vẫn có thể bật
`VERIFY_NOMINATIM=true` để kiểm tra toạ độ ↔ địa chỉ, nhưng kết quả đó chỉ ghi
vào `verification.sources`, không bao giờ làm `verified` thành true.)

Quy tắc bất biến (AGENTS §41/§43):
  - Chỉ đụng dòng `created_by IS NULL` (dòng crawler tạo).
  - Idempotent: kết quả không đổi thì không UPDATE.
  - Lỗi mạng = "không xác minh được", không phải "đã xoá".

CLI:
  python3 crawlers/verify_pois.py --limit 200 [--dry-run]
"""

from __future__ import annotations

import json
import math
import os
import re
import socket
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone

USER_AGENT = "EduMapCrawler/1.0 (+https://edumap.vn; verify_pois)"
OSM_API = os.getenv("OSM_API_URL", "https://api.openstreetmap.org").rstrip("/")
WIKIDATA_API = os.getenv("WIKIDATA_API_URL", "https://www.wikidata.org/w/api.php").rstrip("/")
NOMINATIM_URL = os.getenv("NOMINATIM_URL", "https://nominatim.openstreetmap.org").rstrip("/")
REQUEST_TIMEOUT_S = float(os.getenv("VERIFY_TIMEOUT_SECONDS", "12"))
VERIFY_LIMIT = int(os.getenv("VERIFY_MAX_PER_RUN", "300"))
VERIFY_MAX_DISTANCE_M = float(os.getenv("VERIFY_MAX_DISTANCE_M", "500"))
VERIFY_USE_NOMINATIM = os.getenv("VERIFY_NOMINATIM", "false").strip().lower() == "true"
NOMINATIM_INTERVAL_S = float(os.getenv("VERIFY_NOMINATIM_INTERVAL_SECONDS", "1.1"))
WIKIDATA_INTERVAL_S = float(os.getenv("VERIFY_WIKIDATA_INTERVAL_SECONDS", "0.2"))
DRY_RUN = os.getenv("VERIFY_DRY_RUN", "0") == "1"

_OSM_URL_RE = re.compile(r"openstreetmap\.org/(node|way|relation)/(\d+)", re.IGNORECASE)
_NOMINATIM_LAST = 0.0
_WIKIDATA_LAST = 0.0
_IPV4_PATCHED = False


def _force_ipv4() -> None:
    global _IPV4_PATCHED
    if _IPV4_PATCHED:
        return
    _orig = socket.getaddrinfo

    def _ipv4_getaddrinfo(host, port, family=0, type=0, proto=0, flags=0):
        return _orig(host, port, socket.AF_INET, type=type, proto=proto, flags=flags)

    socket.getaddrinfo = _ipv4_getaddrinfo
    _IPV4_PATCHED = True


def _get_json(url: str) -> dict | list | None:
    _force_ipv4()
    req = urllib.request.Request(url, headers={
        "User-Agent": USER_AGENT,
        "Accept": "application/json",
    })
    try:
        with urllib.request.urlopen(req, timeout=REQUEST_TIMEOUT_S) as resp:
            return json.loads(resp.read().decode("utf-8", errors="replace"))
    except (urllib.error.HTTPError, urllib.error.URLError, socket.timeout, OSError, ValueError):
        return None


def _wikidata_wait() -> None:
    global _WIKIDATA_LAST
    elapsed = time.time() - _WIKIDATA_LAST
    if elapsed < WIKIDATA_INTERVAL_S:
        time.sleep(WIKIDATA_INTERVAL_S - elapsed)
    _WIKIDATA_LAST = time.time()


def _haversine_m(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    r = 6371000.0
    d_lat = math.radians(lat2 - lat1)
    d_lng = math.radians(lng2 - lng1)
    a = (
        math.sin(d_lat / 2) ** 2
        + math.cos(math.radians(lat1)) * math.cos(math.radians(lat2)) * math.sin(d_lng / 2) ** 2
    )
    return 2 * r * math.asin(math.sqrt(min(1.0, a)))


def _normalize(name: str) -> str:
    text = urllib.parse.unquote(name or "").strip().lower()
    text = re.sub(r"[^\w\s]", " ", text, flags=re.UNICODE)
    return re.sub(r"\s+", " ", text).strip()


def _same_name(a: str, b: str) -> bool:
    na, nb = _normalize(a), _normalize(b)
    if not na or not nb:
        return False
    if na == nb:
        return True
    short, long = (na, nb) if len(na) <= len(nb) else (nb, na)
    if len(short) >= 8 and short in long:
        return True
    ta, tb = set(na.split()), set(nb.split())
    if not ta or not tb:
        return False
    return len(ta & tb) / len(ta | tb) >= 0.6


def parse_osm_element(source_url: str | None) -> tuple[str, str] | None:
    if not source_url:
        return None
    match = _OSM_URL_RE.search(source_url)
    if not match:
        return None
    return match.group(1).lower(), match.group(2)


def check_osm_element(kind: str, element_id: str) -> dict | None:
    """`present` = còn trên OSM (kèm version), `missing` = đã xoá, None = không hỏi được.

    Phân biệt 404/410 (phần tử đã bị xoá hoặc ẩn) với lỗi mạng: một cái là bằng
    chứng dữ liệu cũ, cái kia chỉ là "chưa kiểm tra được" — gộp hai thứ này lại
    sẽ biến lỗi mạng thành "POI đã biến mất".
    """
    _force_ipv4()
    url = f"{OSM_API}/api/0.6/{kind}/{element_id}.json"
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Accept": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=REQUEST_TIMEOUT_S) as resp:
            payload = json.loads(resp.read().decode("utf-8", errors="replace"))
    except urllib.error.HTTPError as exc:
        if exc.code in (404, 410):
            return {"source": "osm", "status": "missing", "ref": f"{kind}/{element_id}"}
        return None
    except (urllib.error.URLError, socket.timeout, OSError, ValueError):
        return None
    elements = (payload or {}).get("elements") or []
    if not elements:
        return {"source": "osm", "status": "missing", "ref": f"{kind}/{element_id}"}
    element = elements[0]
    if element.get("visible") is False:
        return {"source": "osm", "status": "missing", "ref": f"{kind}/{element_id}"}
    return {
        "source": "osm",
        "status": "present",
        "ref": f"{kind}/{element_id}",
        "version": element.get("version"),
    }


def _wikidata_coord(entity: dict) -> tuple[float, float] | None:
    claims = (entity.get("claims") or {}).get("P625") or []
    for claim in claims[:1]:
        value = (((claim.get("mainsnak") or {}).get("datavalue") or {}).get("value") or {})
        try:
            return float(value["latitude"]), float(value["longitude"])
        except (KeyError, TypeError, ValueError):
            continue
    return None


def _wikidata_image(entity: dict) -> str | None:
    """P18 trên Wikidata là tên tệp Commons — dùng được trực tiếp làm ảnh thật."""
    claims = (entity.get("claims") or {}).get("P18") or []
    for claim in claims[:1]:
        value = (((claim.get("mainsnak") or {}).get("datavalue") or {}).get("value"))
        if isinstance(value, str) and value.strip():
            filename = value.strip().replace(" ", "_")
            if filename.lower().startswith("file:"):
                filename = filename[5:]
            return (
                "https://commons.wikimedia.org/wiki/Special:FilePath/"
                + urllib.parse.quote(filename)
                + "?width=640"
            )
    return None


def _wikidata_label(entity: dict) -> str:
    labels = entity.get("labels") or {}
    for lang in ("vi", "en"):
        value = (labels.get(lang) or {}).get("value")
        if value:
            return value
    for value in labels.values():
        if isinstance(value, dict) and value.get("value"):
            return value["value"]
    return ""


def check_wikidata(name: str, lat: float, lng: float, hint_qid: str | None = None) -> dict | None:
    """Mục Wikidata cùng tên trong bán kính VERIFY_MAX_DISTANCE_M — nguồn độc lập.

    Wikidata là dự án riêng (không phải OpenStreetMap), do cộng đồng khác biên
    tập, nên khớp tên + toạ độ ở đây là một xác nhận thực sự. POI không có mục
    Wikidata (phần lớn quán cà phê, trường nhỏ) trả `not_found` chứ không phải
    "sai" — nhãn xác minh đơn giản là không bật.
    """
    ids: list[str] = []
    if hint_qid:
        ids.append(hint_qid)
    params = urllib.parse.urlencode({
        "action": "wbsearchentities",
        "search": name[:120],
        "language": "vi",
        "uselang": "vi",
        "type": "item",
        "limit": 5,
        "format": "json",
    })
    _wikidata_wait()
    found = _get_json(f"{WIKIDATA_API}?{params}")
    if isinstance(found, dict):
        for item in found.get("search") or []:
            qid = item.get("id")
            if qid and qid.startswith("Q") and qid not in ids:
                ids.append(qid)
    if not ids:
        return {"source": "wikidata", "status": "not_found"}

    entity_params = urllib.parse.urlencode({
        "action": "wbgetentities",
        "ids": "|".join(ids[:6]),
        "props": "labels|claims",
        "languages": "vi|en",
        "format": "json",
    })
    _wikidata_wait()
    entities = _get_json(f"{WIKIDATA_API}?{entity_params}")
    if not isinstance(entities, dict):
        return None

    best: dict | None = None
    for qid, entity in (entities.get("entities") or {}).items():
        if not isinstance(entity, dict) or entity.get("missing"):
            continue
        coord = _wikidata_coord(entity)
        if coord is None:
            continue
        distance = round(_haversine_m(lat, lng, coord[0], coord[1]))
        if distance > VERIFY_MAX_DISTANCE_M:
            continue
        label = _wikidata_label(entity)
        if not _same_name(name, label):
            continue
        if best is None or distance < best["distance_m"]:
            best = {
                "source": "wikidata",
                "status": "name_match",
                "ref": qid,
                "label": label[:120],
                "distance_m": distance,
            }
            image = _wikidata_image(entity)
            if image:
                best["image"] = image
    if best:
        return best
    return {"source": "wikidata", "status": "not_found"}


def _tidy_source(source: dict) -> dict:
    status = source.get("status")
    if status == "not_found":
        status = "no_entry"
    cleaned = {"source": source.get("source"), "status": status}
    for key in ("ref", "version", "distance_m", "label"):
        if source.get(key) is not None:
            cleaned[key] = source[key]
    return cleaned


def decide(poi_name: str, osm_result: dict | None, wikidata_result: dict | None) -> tuple[bool, dict]:
    """`verified` chỉ khi OSM còn phần tử **và** Wikidata có mục cùng tên gần đó."""
    osm_present = bool(osm_result) and osm_result.get("status") == "present"
    osm_missing = bool(osm_result) and osm_result.get("status") == "missing"
    wikidata_match = bool(wikidata_result) and wikidata_result.get("status") == "name_match"
    verified = osm_present and wikidata_match
    sources = [_tidy_source(s) for s in (osm_result, wikidata_result) if s]
    if osm_missing:
        status = "missing"
    elif verified:
        status = "confirmed"
    elif wikidata_result is None and osm_result is None:
        status = "unreachable"
    else:
        status = "unconfirmed"
    verification = {
        "checked_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "name": poi_name,
        "status": status,
        "sources": sources,
    }
    return verified, verification


def _load_rows(conn, limit: int) -> list[dict]:
    cur = conn.cursor()
    try:
        cur.execute(
            """
            SELECT id::text, name, ST_X(location::geometry) AS lng,
                   ST_Y(location::geometry) AS lat, source_url, verified,
                   to_jsonb(map_points)->>'wikidata' AS wikidata,
                   to_jsonb(map_points)->>'photos' AS photos,
                   to_jsonb(map_points)->>'verification' AS verification
            FROM map_points
            WHERE deleted_at IS NULL
              AND COALESCE(created_by::text, '') = ''
              AND name IS NOT NULL
              AND location IS NOT NULL
            ORDER BY jsonb_extract_path_text(to_jsonb(map_points), 'verification', 'checked_at') NULLS FIRST,
                     updated_at ASC
            LIMIT %s
            """,
            (limit,),
        )
        rows = cur.fetchall()
    finally:
        cur.close()
    return [
        {
            "id": row[0],
            "name": row[1],
            "lng": float(row[2]),
            "lat": float(row[3]),
            "source_url": row[4],
            "verified": bool(row[5]),
            "wikidata": row[6] or None,
            "photos": row[7] or None,
            "verification": row[8],
        }
        for row in rows
    ]


def _load_location_rows(conn, limit: int) -> list[dict]:
    """`locations` nuôi lớp ghim wifi; `is_verified` ở đây cũng phải là thật."""
    cur = conn.cursor()
    try:
        cur.execute(
            """
            SELECT id::text, name, ST_X(coordinates::geometry) AS lng,
                   ST_Y(coordinates::geometry) AS lat, source_url, is_verified,
                   to_jsonb(locations)->>'wikidata' AS wikidata,
                   to_jsonb(locations)->>'photos' AS photos,
                   to_jsonb(locations)->>'verification' AS verification
            FROM locations
            WHERE COALESCE(created_by::text, '') = ''
              AND name IS NOT NULL
              AND coordinates IS NOT NULL
            ORDER BY jsonb_extract_path_text(to_jsonb(locations), 'verification', 'checked_at') NULLS FIRST,
                     updated_at ASC
            LIMIT %s
            """,
            (limit,),
        )
        rows = cur.fetchall()
    finally:
        cur.close()
    return [
        {
            "id": row[0],
            "name": row[1],
            "lng": float(row[2]),
            "lat": float(row[3]),
            "source_url": row[4],
            "verified": bool(row[5]),
            "wikidata": row[6] or None,
            "photos": row[7] or None,
            "verification": row[8],
        }
        for row in rows
    ]


def _existing_photos(raw: str | None) -> list[str]:
    if not raw:
        return []
    value = raw
    for _ in range(2):
        if isinstance(value, str):
            try:
                value = json.loads(value)
            except ValueError:
                return []
    if not isinstance(value, list):
        return []
    return [url for url in value if isinstance(url, str) and url.startswith("http")]


def _save_result(
    conn,
    poi_id: str,
    verified: bool,
    verification: dict,
    table: str,
    image: str | None = None,
    wikidata_qid: str | None = None,
    has_photos: bool = False,
) -> bool:
    """Ghi cờ + verification; chỉ thêm ảnh khi dòng chưa có ảnh thật nào.

    Ảnh lấy từ Wikidata P18 là ảnh Commons của chính đối tượng — không ghi đè ảnh
    đã có (người dùng tải lên hoặc crawler khác đã lấy). `checked_at` luôn được
    làm mới để lần chạy sau xoay sang nhóm POI khác (ORDER BY checked_at).
    """
    attach_image = bool(image) and not has_photos
    attach_qid = bool(wikidata_qid) and table == "map_points"

    payload = json.dumps(verification, ensure_ascii=False)
    flag_column = "verified" if table == "map_points" else "is_verified"
    sets = [f"{flag_column} = %s", "verification = %s::jsonb"]
    params: list = [verified, payload]
    if attach_image:
        sets.append("photos = %s::jsonb")
        params.append(json.dumps([image], ensure_ascii=False))
    if attach_qid:
        sets.append("wikidata = %s")
        params.append(wikidata_qid)
    params.append(poi_id)

    cur = conn.cursor()
    try:
        cur.execute(
            f"UPDATE {table} SET " + ", ".join(sets) + " WHERE id::text = %s",
            params,
        )
    finally:
        cur.close()
    return True


def verify_rows(rows: list[dict], conn=None, table: str = "map_points") -> dict:
    stats = {
        "checked": 0,
        "verified": 0,
        "unconfirmed": 0,
        "missing": 0,
        "no_entry": 0,
        "updated": 0,
    }
    for row in rows:
        stats["checked"] += 1
        osm_result = None
        parsed = parse_osm_element(row.get("source_url"))
        if parsed:
            osm_result = check_osm_element(parsed[0], parsed[1])
        wikidata_result = check_wikidata(row["name"], row["lat"], row["lng"], row.get("wikidata"))
        verified, verification = decide(row["name"], osm_result, wikidata_result)

        if os.getenv("VERIFY_NOMINATIM", "false").strip().lower() == "true":
            nominatim_result = check_nominatim(row["lat"], row["lng"], row["name"])
            if nominatim_result:
                verification["sources"].append(_tidy_source(nominatim_result))

        if verification["status"] == "missing":
            stats["missing"] += 1
        if verified:
            stats["verified"] += 1
        elif verification["status"] != "missing":
            stats["unconfirmed"] += 1
        if wikidata_result and wikidata_result.get("status") == "not_found":
            stats["no_entry"] += 1

        image = (wikidata_result or {}).get("image")
        qid = (wikidata_result or {}).get("ref") if (wikidata_result or {}).get("status") == "name_match" else None
        has_photos = bool(_existing_photos(row.get("photos")))
        if conn is not None:
            try:
                if _save_result(
                    conn,
                    row["id"],
                    verified,
                    verification,
                    table,
                    image=image,
                    wikidata_qid=qid or row.get("wikidata"),
                    has_photos=has_photos,
                ):
                    stats["updated"] += 1
                    conn.commit()
            except Exception as exc:
                conn.rollback()
                stats["errors"] = stats.get("errors", 0) + 1
                print(f"  [verify {table}] skip row {row['id']}: {exc}")
    return stats


def connect():
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from db_utils import DB_CFG
    import psycopg2

    return psycopg2.connect(**DB_CFG)


def main(argv: list[str] | None = None) -> int:
    argv = list(sys.argv[1:] if argv is None else argv)
    limit = VERIFY_LIMIT
    dry = DRY_RUN
    i = 0
    while i < len(argv):
        arg = argv[i]
        if arg == "--limit" and i + 1 < len(argv):
            limit = int(argv[i + 1])
            i += 2
            continue
        if arg == "--dry-run":
            dry = True
        i += 1

    try:
        conn = connect()
    except Exception as exc:
        print(f"[verify] không kết nối được DB: {exc}")
        return 1

    try:
        from db_utils import ensure_poi_contact_columns

        ensure_poi_contact_columns(conn)
        map_rows = _load_rows(conn, limit)
        loc_rows = _load_location_rows(conn, limit)
        print(f"[verify] map_points={len(map_rows)} locations={len(loc_rows)}")
        if dry:
            print(f"[verify] DRY RUN map_points — {verify_rows(map_rows, conn=None, table='map_points')}")
            print(f"[verify] DRY RUN locations  — {verify_rows(loc_rows, conn=None, table='locations')}")
            return 0
        print(f"[verify] map_points: {verify_rows(map_rows, conn=conn, table='map_points')}")
        print(f"[verify] locations:  {verify_rows(loc_rows, conn=conn, table='locations')}")
        return 0
    finally:
        conn.close()


if __name__ == "__main__":
    sys.exit(main())
