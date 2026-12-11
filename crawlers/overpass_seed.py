# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""
Overpass POI seed — lấy POI giáo dục/wifi thật từ OpenStreetMap (Overpass mirror)
và upsert vào Postgres (map_points + locations).

Chỉ đọc dữ liệu công khai đã publish trên OpenStreetMap; không bịa name/toạ độ,
description luôn kết thúc bằng provenance chuẩn AGENTS.md §26.

CLI:
  python3 crawlers/overpass_seed.py --bbox "10.75,106.60,11.20,107.20" --dry-run
"""

from __future__ import annotations

import json
import os
import socket
import sys
import time
import urllib.parse
import urllib.request
from collections import Counter
from datetime import datetime, timezone

OVERPASS_ENDPOINTS = [
    "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
    "https://overpass.private.coffee/api/interpreter",
    "https://overpass-api.de/api/interpreter",
]
USER_AGENT = "EduMapCrawler/1.0"
REQUEST_TIMEOUT_S = 90
# Vùng "Thành phố Đồng Nai" 2025 = Đồng Nai + Bình Dương + Bà Rịa–Vũng Tàu
# (ranh giới geoBoundaries VNM-ADM1). S, W, N, E.
DEFAULT_BBOX = "10.32,106.36,11.55,107.56"
DEFAULT_SCOPE = "dong_nai"
OSM_COPYRIGHT_URL = "https://www.openstreetmap.org/copyright"

EDU_AMENITIES = "school|university|library|kindergarten|college|language_school"
STUDY_AMENITIES = "cafe|library|community_centre"

WIFI_CATEGORY_ID = 6
AMENITY_LOCATION_CATEGORY_ID = {"university": 1, "school": 2, "library": 3, "cafe": 8}

# Chỉ những nơi mà wifi là "wifi phục vụ học tập" mới đáng lên bản đồ giáo dục.
# Khách sạn/quán bar/nhà hàng/tiệm sửa xe có internet_access=wlan trên OSM rất
# nhiều, nhưng ghim wifi ở đó là vô nghĩa với người tìm chỗ học (§26/§30).
WIFI_VENUE_AMENITIES = {
    "cafe", "library", "community_centre", "college", "school",
    "university", "kindergarten", "language_school", "coworking_space",
}

# Loại khỏi danh sách wifi (dù có internet_access=wlan).
WIFI_VENUE_DENY = {
    "hotel", "hostel", "guest_house", "motel", "bar", "pub", "nightclub",
    "restaurant", "fast_food", "food_court", "biergarten", "casino",
    "karaoke_box", "stripclub", "brothel", "car_repair", "car_wash",
    "fuel", "bank", "atm", "pharmacy", "hospital", "clinic", "dentist",
    "veterinary", "spa", "beauty", "hairdresser", "laundry", "dry_cleaning",
    "marketplace", "supermarket", "convenience", "mall", "department_store",
}

_INTERNET_ACCESS_LABELS = {
    "yes": "có internet",
    "wlan": "wifi không dây",
    "terminal": "máy tính kết nối internet dùng chung",
    "no": "không có internet",
}

_good_endpoint = 0
_ipv4_patched = False
_LAST_QUERY_STATS: list[tuple[int, int]] = []


def _force_ipv4() -> None:
    global _ipv4_patched
    if _ipv4_patched:
        return
    _orig = socket.getaddrinfo

    def _ipv4_getaddrinfo(host, port, family=0, type=0, proto=0, flags=0):
        return _orig(host, port, socket.AF_INET, type=type, proto=proto, flags=flags)

    socket.getaddrinfo = _ipv4_getaddrinfo
    _ipv4_patched = True


def _parse_bbox(bbox: str) -> str:
    parts = [p.strip() for p in bbox.split(",")]
    if len(parts) != 4:
        raise ValueError(f"bbox phải có 4 giá trị S,W,N,E: {bbox!r}")
    s, w, n, e = (float(p) for p in parts)
    if not (s < n and w < e):
        raise ValueError(f"bbox sai thứ tự (cần S,W,N,E): {bbox!r}")
    return f"{s},{w},{n},{e}"


def _query_union(selector: str, coords: str) -> str:
    return f"[out:json][timeout:{REQUEST_TIMEOUT_S}];(node{selector}({coords});way{selector}({coords}););out center tags;"


def _build_queries(coords: str) -> list[str]:
    edu = f'["amenity"~"^{EDU_AMENITIES}$"][name]'
    study = f'["amenity"~"^{STUDY_AMENITIES}$"]["internet_access"~"^(yes|wlan|terminal)$"][name]'
    wlan = '["internet_access"="wlan"][name]'
    return [
        _query_union(edu, coords),
        _query_union(study, coords),
        _query_union(wlan, coords),
    ]


def _post_overpass(endpoint: str, ql: str) -> dict:
    body = urllib.parse.urlencode({"data": ql}).encode("utf-8")
    req = urllib.request.Request(
        endpoint,
        data=body,
        headers={
            "User-Agent": USER_AGENT,
            "Content-Type": "application/x-www-form-urlencoded",
            "Accept": "application/json",
        },
    )
    with urllib.request.urlopen(req, timeout=REQUEST_TIMEOUT_S) as resp:
        return json.loads(resp.read().decode("utf-8"))


def _post_query(ql: str) -> dict:
    global _good_endpoint
    attempts = int(os.getenv("OVERPASS_RETRIES", "3"))
    last_err = None
    for attempt in range(attempts):
        order = OVERPASS_ENDPOINTS[_good_endpoint:] + OVERPASS_ENDPOINTS[:_good_endpoint]
        for endpoint in order:
            try:
                data = _post_overpass(endpoint, ql)
                _good_endpoint = OVERPASS_ENDPOINTS.index(endpoint)
                remark = (data.get("remark") or "").strip()
                if remark:
                    print(f"  [overpass] endpoint {endpoint} remark: {remark}")
                return data
            except Exception as exc:
                last_err = exc
                print(f"  [overpass] endpoint lỗi {endpoint}: {exc}")
                time.sleep(3.0)
        if attempt + 1 < attempts:
            wait = 20.0 * (attempt + 1)
            print(f"  [overpass] cả 3 endpoint lỗi (lần {attempt + 1}/{attempts}), chờ {wait:.0f}s thử lại")
            time.sleep(wait)
    raise RuntimeError(f"Cả 3 Overpass endpoint đều lỗi sau {attempts} vòng: {last_err}")


def _category_for(amenity: str):
    """Phân loại POI. Trả `None` cho amenity nằm ngoài taxonomy — trước đây mọi
    thứ lạ đều thành "wifi", khiến khách sạn/bar/nhà hàng hiện lên như ghim wifi
    học tập (§30.1)."""
    amenity = (amenity or "").strip()
    if amenity in ("school", "language_school", "driving_school", "college", "kindergarten"):
        return "school"
    if amenity == "university":
        return "university"
    if amenity == "library":
        return "library"
    if amenity in ("cafe", "coffee"):
        return "cafe"
    return None


def _address_from_tags(tags: dict) -> str:
    house = (tags.get("addr:housenumber") or "").strip()
    street = (tags.get("addr:street") or "").strip()
    city = (tags.get("addr:city") or "").strip()
    street_part = f"{house} {street}".strip()
    parts = [p for p in (street_part, city) if p]
    return ", ".join(parts)


def _contact_website(tags: dict) -> str | None:
    for key in ("website", "contact:website", "url", "website:official"):
        value = (tags.get(key) or "").strip()
        if value.startswith("http://") or value.startswith("https://"):
            return value[:300]
    return None


def _contact_phone(tags: dict) -> str | None:
    for key in ("phone", "contact:phone", "contact:mobile", "mobile"):
        value = (tags.get(key) or "").strip()
        if value:
            return value[:50]
    return None


def _district(tags: dict) -> str | None:
    for key in ("addr:district", "addr:subdistrict", "addr:city", "addr:town"):
        value = (tags.get(key) or "").strip()
        if value:
            return value[:100]
    return None


def _province(tags: dict) -> str | None:
    value = (tags.get("addr:province") or tags.get("addr:state") or "").strip()
    return value[:100] if value else None


def _wikidata(tags: dict) -> str | None:
    value = (tags.get("wikidata") or "").strip()
    if value.startswith("Q") and value[1:].isdigit():
        return value[:20]
    return None


def _photos_from_tags(tags: dict) -> list[str]:
    """Ảnh thật có sẵn trong tag OSM — không tốn request nào.

    `wikimedia_commons` trỏ tới một tệp trên Wikimedia Commons; `Special:FilePath`
    phục vụ đúng tệp đó với `width` cho trước, nên URL dùng được trực tiếp trong
    popup. `image` đôi khi là URL http(s) đầy đủ. Không đoán URL khi tag không
    phải tên tệp hợp lệ.
    """
    out: list[str] = []
    commons = (tags.get("wikimedia_commons") or "").strip()
    if commons:
        filename = commons
        if filename.lower().startswith("file:"):
            filename = filename[5:]
        filename = filename.strip()
        if filename and not filename.lower().startswith(("category:", "http://", "https://")):
            out.append(
                "https://commons.wikimedia.org/wiki/Special:FilePath/"
                + urllib.parse.quote(filename.replace(" ", "_"))
                + "?width=640"
            )
    image = (tags.get("image") or "").strip()
    if image.startswith(("http://", "https://")) and image not in out:
        out.append(image[:500])
    return out[:3]


# Tên loại tiếng Việt cho mô tả ngắn. Mô tả của popup bản đồ phải đọc được như
# một câu, không phải nhãn OSM thô ("coffee_shop, regional, bubble_tea").
_CATEGORY_LABELS = {
    "school": "Trường học",
    "university": "Trường đại học / cao đẳng",
    "library": "Thư viện",
    "bookstore": "Nhà sách",
    "lab": "Phòng thí nghiệm",
    "wifi": "Điểm wifi công cộng",
    "cafe": "Quán cà phê",
    "restaurant": "Nhà hàng",
    "market": "Chợ / siêu thị",
    "convenience": "Cửa hàng tiện lợi",
}

# Các tag cuisine OSM là mã tiếng Anh; chỉ nhóm nào đọc được bằng tiếng Việt mới
# đưa vào mô tả. Còn lại bỏ hẳn — danh sách "coffee_shop, tea, regional" không
# giúp gì người đọc và chiếm chỗ trong popup nhỏ.
_CUISINE_LABELS = {
    "coffee_shop": "cà phê",
    "vietnamese": "món Việt",
    "regional": "món địa phương",
    "tea": "trà",
    "tea_house": "trà",
    "bubble_tea": "trà sữa",
    "juice": "nước ép",
    "breakfast": "điểm tâm",
    "fast_food": "đồ ăn nhanh",
    "pizza": "pizza",
    "burger": "burger",
    "noodle": "mì / phở",
    "pho": "phở",
    "rice": "cơm",
    "bakery": "bánh",
    "dessert": "tráng miệng",
    "ice_cream": "kem",
    "seafood": "hải sản",
    "vegetarian": "món chay",
}


def _cuisine_vi(raw: str) -> str:
    items = []
    for part in (raw or "").replace(";", ",").split(","):
        key = part.strip().lower()
        if not key:
            continue
        label = _CUISINE_LABELS.get(key)
        if label and label not in items:
            items.append(label)
    return ", ".join(items[:3])


def _build_description(category: str, tags: dict) -> str:
    """Một câu mô tả ngắn cho popup bản đồ.

    Trước đây hàm này nhồi mọi tag OSM ("internet: wifi không dây · có chỗ ngồi
    ngoài trời · giờ mở cửa: Mo-Su 07:00-22:00 · món: coffee_shop, regional,
    bubble_tea") rồi nối thêm dòng "Nguồn chính thức: … · Kiểm chứng: …". Trong
    popup 420px, phần nguồn chiếm 3 dòng và tag thô chiếm 2 dòng, đẩy danh sách
    tiện ích xuống dưới (ảnh chủ repo 2026-12-09). Nguồn đã có `source_url` riêng
    (link "Nguồn chính thức ↗"), nên **không** lặp lại trong mô tả.
    """
    base = _CATEGORY_LABELS.get(category, "Địa điểm giáo dục")
    parts = []
    if category in ("wifi", "cafe"):
        access = _INTERNET_ACCESS_LABELS.get((tags.get("internet_access") or "").strip())
        if access:
            parts.append(access)
    cuisine = _cuisine_vi(tags.get("cuisine") or "")
    if cuisine and category in ("cafe", "restaurant", "fast_food"):
        parts.append(cuisine)
    if (tags.get("outdoor_seating") or "").strip() == "yes":
        parts.append("có chỗ ngồi ngoài trời")
    operator = (tags.get("operator") or "").strip()
    if operator and category in ("library", "university", "school"):
        parts.append(f"đơn vị {operator}")
    if not parts:
        return base
    return f"{base} · " + " · ".join(parts[:3])


# Đa giác vùng Đồng Nai mới (MULTIPOLYGON, lng lat). Nguồn:
# frontend/public/geo/dong-nai-focus.json — geoBoundaries VNM-ADM1 (CC BY 4.0).
DONG_NAI_POLYGON = [
    # Đồng Nai
    [[107.4923,10.7196],[107.4917,10.7223],[107.4973,10.7394],[107.5074,10.7493],
     [107.5018,10.7642],[107.5069,10.7753],[107.5119,10.7792],[107.5243,10.7814],
     [107.5361,10.788],[107.544,10.7974],[107.5513,10.8129],[107.5524,10.8267],
     [107.5412,10.8565],[107.5395,10.8808],[107.544,10.9106],[107.5412,10.9255],
     [107.5412,10.9443],[107.531,10.9677],[107.5301,10.9841],[107.5231,10.9987],
     [107.5038,11.0117],[107.4853,11.016],[107.4616,11.0186],[107.4379,11.0255],
     [107.4238,11.0307],[107.3983,11.0462],[107.4335,11.0893],[107.4458,11.0971],
     [107.4493,11.1143],[107.4449,11.1264],[107.4405,11.1514],[107.4642,11.1799],
     [107.4809,11.2178],[107.4923,11.2333],[107.5143,11.2462],[107.531,11.2747],
     [107.5284,11.3238],[107.5319,11.3488],[107.5345,11.3571],[107.512,11.3735],
     [107.5022,11.3834],[107.4902,11.3989],[107.4876,11.4157],[107.4848,11.424],
     [107.48,11.4293],[107.474,11.4312],[107.4664,11.4299],[107.4554,11.4247],
     [107.4462,11.4244],[107.4392,11.4281],[107.4348,11.433],[107.438,11.4442],
     [107.4421,11.4501],[107.449,11.4544],[107.4645,11.4743],[107.4652,11.4792],
     [107.4573,11.4876],[107.4519,11.4966],[107.4447,11.5019],[107.4354,11.5063],
     [107.414,11.5142],[107.3976,11.518],[107.3846,11.5172],[107.3763,11.5224],
     [107.3731,11.5291],[107.3607,11.5416],[107.3465,11.5476],[107.3136,11.5464],
     [107.306,11.5426],[107.2568,11.5322],[107.2243,11.5236],[107.1707,11.5064],
     [107.1408,11.4987],[107.1048,11.484],[107.0837,11.4702],[107.0705,11.4427],
     [107.0714,11.4091],[107.0521,11.3798],[107.0336,11.3574],[106.9703,11.3109],
     [106.9495,11.3054],[106.944,11.304],[106.9325,11.2773],[106.9211,11.2566],
     [106.9062,11.2204],[106.9,11.2143],[106.9,11.1928],[106.915,11.179],
     [106.9369,11.1643],[106.9492,11.1359],[106.9492,11.1074],[106.9369,11.0565],
     [106.9097,11.0194],[106.8763,11.0134],[106.8499,11.0169],[106.8113,11.0194],
     [106.7831,11.0056],[106.7673,10.9824],[106.77,10.9522],[106.7743,10.9245],
     [106.8033,10.9107],[106.8113,10.9098],[106.8244,10.9082],[106.8411,10.8831],
     [106.8429,10.8512],[106.8701,10.821],[106.8772,10.8029],[106.8701,10.7787],
     [106.8631,10.7692],[106.8473,10.7536],[106.828,10.7433],[106.7946,10.7303],
     [106.7726,10.7157],[106.7471,10.7018],[106.7286,10.6889],[106.7374,10.663],
     [106.7533,10.6422],[106.7849,10.6267],[106.8165,10.6146],[106.8359,10.6112],
     [106.8534,10.6112],[106.8798,10.6077],[106.8904,10.5982],[106.9009,10.5818],
     [106.9114,10.574],[106.9343,10.5585],[106.9703,10.5446],[106.9835,10.5498],
     [106.9888,10.5619],[106.9844,10.5783],[106.9844,10.5878],[106.9879,10.5991],
     [107.0072,10.606],[107.0037,10.6215],[107.0107,10.6371],[107.0231,10.6509],
     [107.0354,10.6578],[107.0784,10.6414],[107.0986,10.6517],[107.1197,10.6673],
     [107.1276,10.6932],[107.1285,10.7079],[107.1311,10.7174],[107.1593,10.7295],
     [107.1733,10.7416],[107.1883,10.7441],[107.2067,10.7303],[107.2322,10.7234],
     [107.2638,10.7182],[107.2788,10.7062],[107.2814,10.6837],[107.2946,10.6552],
     [107.328,10.6569],[107.3429,10.6751],[107.3596,10.7044],[107.386,10.7407],
     [107.4053,10.7571],[107.4203,10.7545],[107.4475,10.7424],[107.4765,10.7226]],
    # Bình Dương
    [[106.4644,11.1296],[106.4682,11.1272],[106.4764,11.1342],[106.4914,11.1342],
     [106.5037,11.1298],[106.5186,11.0953],[106.5221,11.0626],[106.5274,11.0574],
     [106.5502,11.0479],[106.5713,11.0436],[106.6003,11.0315],[106.6118,11.0108],
     [106.6179,10.9918],[106.6337,10.9565],[106.6715,10.9082],[106.6917,10.8754],
     [106.7111,10.8633],[106.7322,10.8633],[106.7541,10.8685],[106.7691,10.8745],
     [106.8069,10.8849],[106.8121,10.9021],[106.8113,10.9098],[106.8033,10.9107],
     [106.7743,10.9245],[106.77,10.9522],[106.7673,10.9824],[106.7831,11.0056],
     [106.8113,11.0194],[106.8499,11.0169],[106.8763,11.0134],[106.9097,11.0194],
     [106.9369,11.0565],[106.9492,11.1074],[106.9492,11.1359],[106.9369,11.1643],
     [106.915,11.179],[106.9,11.1928],[106.9,11.2143],[106.9062,11.2204],
     [106.9211,11.2566],[106.9325,11.2773],[106.944,11.304],[106.9495,11.3054],
     [106.9248,11.3107],[106.9198,11.3174],[106.9079,11.3202],[106.896,11.3171],
     [106.8859,11.3118],[106.8557,11.291],[106.8453,11.2973],[106.8481,11.3217],
     [106.8478,11.3294],[106.8445,11.3372],[106.8353,11.3389],[106.8049,11.3389],
     [106.783,11.3411],[106.7695,11.351],[106.7633,11.3698],[106.7684,11.3918],
     [106.7768,11.399],[106.7948,11.4205],[106.7926,11.4326],[106.7723,11.4453],
     [106.7594,11.4337],[106.7453,11.4106],[106.6947,11.3615],[106.6829,11.3444],
     [106.6699,11.3323],[106.6519,11.3201],[106.6345,11.324],[106.6086,11.3427],
     [106.5721,11.3372],[106.5563,11.3494],[106.5518,11.3615],[106.549,11.378],
     [106.5546,11.3891],[106.5681,11.4012],[106.5704,11.4216],[106.5659,11.4277],
     [106.5147,11.4519],[106.495,11.4635],[106.4714,11.4729],[106.4506,11.4751],
     [106.4464,11.4727],[106.4438,11.4712],[106.436,11.4569],[106.3988,11.4111],
     [106.3853,11.3758],[106.3707,11.3461],[106.3654,11.3245],[106.3629,11.3065],
     [106.3629,11.2793],[106.3816,11.2203],[106.4025,11.1903],[106.4169,11.1642],
     [106.4277,11.1515],[106.4507,11.1395]],
    # Bà Rịa–Vũng Tàu
    [[107.0072,10.606],[107.0113,10.6034],[107.022,10.5918],[107.0243,10.5802],
     [107.0158,10.5581],[107.0226,10.547],[107.031,10.5415],[107.0147,10.5072],
     [107.0143,10.4937],[107.0282,10.4668],[107.0395,10.4585],[107.0586,10.4408],
     [107.0738,10.4381],[107.0997,10.4359],[107.1086,10.4259],[107.1081,10.4088],
     [107.0946,10.3988],[107.067,10.3899],[107.0625,10.37],[107.0635,10.3606],
     [107.0758,10.3346],[107.0828,10.3268],[107.0907,10.332],[107.0995,10.3441],
     [107.1109,10.3536],[107.1382,10.3692],[107.154,10.383],[107.1725,10.4046],
     [107.1812,10.4098],[107.1883,10.4081],[107.2076,10.3977],[107.2164,10.3882],
     [107.2322,10.3761],[107.2524,10.377],[107.2718,10.3899],[107.2858,10.4029],
     [107.3025,10.4245],[107.3236,10.4401],[107.3368,10.4548],[107.3552,10.4608],
     [107.3816,10.4651],[107.4317,10.4651],[107.4493,10.4712],[107.4642,10.4876],
     [107.4827,10.4962],[107.5126,10.5058],[107.5249,10.5222],[107.5424,10.5377],
     [107.5459,10.544],[107.5436,10.5544],[107.5333,10.5686],[107.5153,10.6217],
     [107.508,10.6515],[107.5074,10.6642],[107.5035,10.6819]],
]


def _point_in_polygon(lat: float, lng: float) -> bool:
    """Ray-casting: điểm có nằm trong vùng Đồng Nai mới không."""
    for ring in DONG_NAI_POLYGON:
        inside = False
        n = len(ring)
        j = n - 1
        for i in range(n):
            xi, yi = ring[i]
            xj, yj = ring[j]
            if ((yi > lat) != (yj > lat)) and (
                lng < (xj - xi) * (lat - yi) / ((yj - yi) or 1e-12) + xi
            ):
                inside = not inside
            j = i
        if inside:
            return True
    return False


def _to_poi(el: dict, date_str: str, scope: str):
    tags = el.get("tags") or {}
    name = (tags.get("name") or "").strip()
    etype = el.get("type")
    if etype == "node":
        lat, lng = el.get("lat"), el.get("lon")
    elif etype == "way":
        center = el.get("center") or {}
        lat, lng = center.get("lat"), center.get("lon")
    else:
        lat, lng = None, None
    if not name or lat is None or lng is None:
        return None
    if len(name) < 3 or name.isdigit():
        return None
    # Chỉ nhận POI trong vùng Đồng Nai mới (§43) — Overpass bbox là hình chữ
    # nhật nên vẫn trả điểm của tỉnh lân cận ở góc bbox.
    if not _point_in_polygon(float(lat), float(lng)):
        return None
    amenity = (tags.get("amenity") or "").strip()
    category = _category_for(amenity)

    # Điểm wifi chỉ lấy từ những địa điểm học tập, không lấy khách sạn/bar/...
    if amenity in WIFI_VENUE_DENY:
        return None
    if category is None:
        # amenity lạ nhưng có internet_access → chỉ nhận nếu thuộc nhóm venue học
        if tags.get("internet_access") in ("yes", "wlan", "terminal") \
                and amenity in WIFI_VENUE_AMENITIES:
            category = "wifi"
        else:
            return None

    # Giữ nguyên tên gốc: thêm "— Wifi" vào tên quán làm nhãn ghim dài và trùng
    # với mô tả ("Quán cà phê · wifi không dây") — bản đồ đã có lớp Wifi riêng.
    display = name
    # Không nối "Nguồn chính thức: …" vào mô tả nữa: popup Leaflet đã hiển thị
    # link riêng từ `source_url`, và dòng nguồn chiếm 3 dòng trong khung 260px
    # (ảnh chủ repo 2026-12-09). Backend vẫn cắt phần nguồn ở dữ liệu cũ.
    description = _build_description(category, tags)
    return {
        "name": display,
        "lat": float(lat),
        "lng": float(lng),
        "address": _address_from_tags(tags),
        "category": category,
        "amenity": amenity,
        "description": description,
        "source": "overpass",
        "source_url": f"https://www.openstreetmap.org/{etype}/{el.get('id')}",
        "photos": _photos_from_tags(tags),
        "location_scope": scope,
        "website": _contact_website(tags),
        "phone": _contact_phone(tags),
        "opening_hours": (tags.get("opening_hours") or "").strip()[:120] or None,
        "district": _district(tags),
        "province": _province(tags),
        "wikidata": _wikidata(tags),
    }


def fetch_overpass_pois(bbox: str) -> list[dict]:
    _force_ipv4()
    coords = _parse_bbox(bbox)
    scope = os.getenv("OVERPASS_SCOPE", DEFAULT_SCOPE)
    date_str = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    max_elements = int(os.getenv("OVERPASS_MAX_ELEMENTS", "1200"))
    queries = _build_queries(coords)
    elements = []
    _LAST_QUERY_STATS.clear()
    for idx, ql in enumerate(queries, start=1):
        data = _post_query(ql)
        batch = data.get("elements") or []
        _LAST_QUERY_STATS.append((idx, len(batch)))
        print(f"  [overpass] query {idx}/{len(queries)} -> {len(batch)} elements")
        elements.extend(batch)
        time.sleep(1.0)
    seen = set()
    out = []
    per_cap = int(os.getenv("OVERPASS_MAX_PER_CATEGORY", "600"))
    cat_seen: dict[str, int] = {}
    for el in elements:
        poi = _to_poi(el, date_str, scope)
        if poi is None:
            continue
        cat = poi["category"]
        if cat_seen.get(cat, 0) >= per_cap:
            continue
        key = (poi["name"].lower(), round(poi["lat"], 5), round(poi["lng"], 5))
        if key in seen:
            continue
        seen.add(key)
        cat_seen[cat] = cat_seen.get(cat, 0) + 1
        out.append(poi)
        if len(out) >= max_elements:
            print(f"  [overpass] đạt cap OVERPASS_MAX_ELEMENTS={max_elements}")
            break
    print(f"  [overpass] per-category: {dict(cat_seen)} (cap {per_cap}/loại)")
    return out


def _location_category_id(p: dict):
    if (p.get("category") or "") == "wifi":
        return WIFI_CATEGORY_ID
    return AMENITY_LOCATION_CATEGORY_ID.get((p.get("amenity") or "").strip())


def upsert_locations(conn, pois: list[dict]) -> tuple[int, int, int]:
    """Upsert vào bảng locations: dedup (name + 100m), không đụng dòng do user tạo."""
    from psycopg2.extras import Json

    if os.path.dirname(os.path.abspath(__file__)) not in sys.path:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from db_utils import ensure_poi_contact_columns

    ensure_poi_contact_columns(conn)
    inserted = updated = skipped = 0
    cur = conn.cursor()
    try:
        for p in pois:
            name = (p.get("name") or "")[:255]
            lat = round(float(p["lat"]), 7)
            lng = round(float(p["lng"]), 7)
            if not name:
                continue
            cur.execute(
                """
                SELECT id::text, created_by FROM locations
                WHERE LOWER(name) = LOWER(%s)
                  AND ST_DWithin(coordinates, ST_SetSRID(ST_MakePoint(%s, %s), 4326)::geography, 100)
                LIMIT 1
                """,
                (name, lng, lat),
            )
            row = cur.fetchone()
            desc = (p.get("description") or "")[:500]
            source_url = (p.get("source_url") or "") or None
            website = p.get("website")
            phone = p.get("phone")
            hours = p.get("opening_hours")
            district = p.get("district")
            province = p.get("province")
            wikidata = p.get("wikidata")
            photos = p.get("photos") or []
            if row:
                if row[1] is not None:
                    skipped += 1
                    continue
                cur.execute(
                    """
                    UPDATE locations
                    SET description = COALESCE(NULLIF(%s, ''), description),
                        source_url = COALESCE(%s, source_url),
                        website = COALESCE(%s, website),
                        phone = COALESCE(%s, phone),
                        opening_hours = COALESCE(%s, opening_hours),
                        district = COALESCE(%s, district),
                        province = COALESCE(%s, province),
                        wikidata = COALESCE(%s, wikidata),
                        photos = COALESCE(%s::jsonb, photos),
                        updated_at = NOW()
                    WHERE id::text = %s
                    """,
                    (desc, source_url, website, phone, hours, district, province,
                     wikidata, Json(photos) if photos else None, row[0]),
                )
                updated += 1
                continue
            category_id = _location_category_id(p)
            cur.execute(
                """
                INSERT INTO locations (name, description, category_id, coordinates, address,
                                       photos, source_url, website, phone, opening_hours,
                                       district, province, wikidata, status, is_verified, created_at, updated_at)
                VALUES (%s, %s, %s,
                        ST_SetSRID(ST_MakePoint(%s, %s), 4326)::geography,
                        %s, %s, %s, %s, %s, %s, %s, %s, %s, 'active', false, NOW(), NOW())
                """,
                (
                    name,
                    desc,
                    category_id,
                    lng,
                    lat,
                    (p.get("address") or "") or None,
                    Json(photos) if photos else None,
                    source_url,
                    website,
                    phone,
                    hours,
                    district,
                    province,
                    wikidata,
                ),
            )
            inserted += 1
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        cur.close()
    return inserted, updated, skipped


def _db_preview_counts(pois: list[dict]):
    if not os.getenv("DB_HOST"):
        return None
    try:
        import psycopg2

        if os.path.dirname(os.path.abspath(__file__)) not in sys.path:
            sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        from db_utils import DB_CFG

        conn = psycopg2.connect(**DB_CFG)
    except Exception as exc:
        print(f"  [overpass] không xem trước được DB: {exc}")
        return None
    ins = upd = skp = 0
    try:
        cur = conn.cursor()
        for p in pois:
            name = (p.get("name") or "")[:255]
            lat = round(float(p["lat"]), 7)
            lng = round(float(p["lng"]), 7)
            cur.execute(
                """
                SELECT id::text, created_by FROM locations
                WHERE LOWER(name) = LOWER(%s)
                  AND ST_DWithin(coordinates, ST_SetSRID(ST_MakePoint(%s, %s), 4326)::geography, 100)
                LIMIT 1
                """,
                (name, lng, lat),
            )
            row = cur.fetchone()
            if row is None:
                ins += 1
            elif row[1] is not None:
                skp += 1
            else:
                upd += 1
        cur.close()
    except Exception as exc:
        print(f"  [overpass] DB preview lỗi: {exc}")
        return None
    finally:
        conn.close()
    return ins, upd, skp


def _write_databases(pois: list[dict]):
    scripts_dir = os.path.join(
        os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "scripts"
    )
    if scripts_dir not in sys.path:
        sys.path.insert(0, scripts_dir)
    from crawl_pois_vietnam import upsert_postgres

    import psycopg2

    if os.path.dirname(os.path.abspath(__file__)) not in sys.path:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from db_utils import DB_CFG

    map_inserted, map_skipped = upsert_postgres(pois)
    conn = psycopg2.connect(**DB_CFG)
    try:
        loc = upsert_locations(conn, pois)
    finally:
        conn.close()
    return map_inserted, map_skipped, loc


def main(argv: list[str] | None = None) -> int:
    argv = list(sys.argv[1:] if argv is None else argv)
    bbox = os.getenv("OVERPASS_BBOX", DEFAULT_BBOX)
    dry = False
    i = 0
    while i < len(argv):
        arg = argv[i]
        if arg == "--bbox" and i + 1 < len(argv):
            bbox = argv[i + 1]
            i += 2
            continue
        if arg == "--dry-run":
            dry = True
        i += 1

    print(
        f"[overpass] bbox={bbox} scope={os.getenv('OVERPASS_SCOPE', DEFAULT_SCOPE)} "
        f"max={os.getenv('OVERPASS_MAX_ELEMENTS', '1200')}"
    )
    pois = fetch_overpass_pois(bbox)
    counts = Counter(p["category"] for p in pois)
    print(f"[overpass] sau dedup: {len(pois)} POI | theo category: {dict(counts)}")
    for cat in sorted(counts):
        samples = [p["name"] for p in pois if p["category"] == cat][:3]
        print(f"  {cat}: {counts[cat]} | mẫu: {' | '.join(samples)}")

    if dry:
        print("[overpass] DRY RUN — không ghi DB.")
        preview = _db_preview_counts(pois)
        if preview:
            print(
                f"  dự kiến insert={preview[0]} update={preview[1]} skip={preview[2]} "
                f"(đối chiếu DB, chỉ SELECT)"
            )
        else:
            print(
                f"  dự kiến insert ~{len(pois)} (chưa đối chiếu DB — đặt DB_HOST để xem trước)"
            )
        return 0

    map_inserted, map_skipped, (loc_ins, loc_upd, loc_skp) = _write_databases(pois)
    print(f"[overpass] map_points: inserted={map_inserted} skipped={map_skipped}")
    print(
        f"[overpass] locations: inserted={loc_ins} updated={loc_upd} skipped={loc_skp}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
