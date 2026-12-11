# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.


import os, sys, datetime
sys.path.insert(0, os.path.dirname(__file__))
from db_utils import get_conn, upsert_rows, Jsonb, sync_seq
from crawl_scope import crawl_years, year_scope_range

_YEAR_MIN, _YEAR_MAX = year_scope_range()

def _svg_icon(char="🏆"):
    return f"data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' width='48' height='48'><text y='34' font-size='28' text-anchor='middle'>{char}</text></svg>"

BADGES = [
    {"name": "Đại Sứ Bản Đồ", "description": "Khám phá 10 địa điểm trên bản đồ", "icon_url": _svg_icon("🔵"), "category": "map", "points_criteria": 50, "rarity": "bronze"},
    {"name": "Chiến Binh Xanh Biên Hòa", "description": "Hoàn thành 5 thách thức xanh", "icon_url": None, "category": "green", "points_criteria": 100, "rarity": "silver"},
    {"name": "Mentor Uy Tín", "description": "Được cộng đồng đánh giá cao", "icon_url": None, "category": "mentor", "points_criteria": 200, "rarity": "gold"},
    {"name": "Chuyên Gia STEM", "description": "Hoàn thành 3 dự án STEM", "icon_url": None, "category": "stem", "points_criteria": 300, "rarity": "gold"},
    {"name": "Thủ Khoa Học Liệu", "description": "Đạt 9 điểm trên 10 môn", "icon_url": None, "category": "study", "points_criteria": 500, "rarity": "platinum"},
    {"name": "Sinh Viên Mạng Lưới", "description": "Kết nối 20 bạn cùng trường", "icon_url": None, "category": "social", "points_criteria": 150, "rarity": "silver"},
    {"name": "Khám Phá Việt", "description": "Tới 5 tỉnh/thành", "icon_url": None, "category": "map", "points_criteria": 80, "rarity": "bronze"},
    {"name": "Nhà Từ Thiện", "description": "Tham gia 3 chiến dịch quyên góp", "icon_url": None, "category": "donate", "points_criteria": 120, "rarity": "silver"},
]

GREEN_CHALLENGES = [
    # §26 data policy: chỉ seed thách thức xanh có nguồn chính thức. Ba bản ghi
    # cũ ("Trồng cây xanh", "Ngày hội đi bộ xanh", "Chương trình tái chế rác
    # thải") do module này tự đặt, không có nguồn → đã xoá khỏi danh sách và
    # được dọn khỏi DB bởi migrations/seed_production.sql.
    # Nguồn chiến dịch thật nằm ở scripts/real_vn_data.py:GREEN_CHALLENGES.
]

def run():
    print("gamification_crawler: start")
    print(f"  [scope] crawl_years={crawl_years()} | green challenge dates span {_YEAR_MIN}-{_YEAR_MAX}")
    conn = get_conn()
    try:
        sync_seq(conn, "badges")
        rb = upsert_rows(conn, "badges", BADGES, ["name"])
        rg = upsert_rows(conn, "green_challenges", [{**c, "participant_count": 0} for c in GREEN_CHALLENGES], ["title", "type"])
        print(f"gamification_crawler badges: {rb}")
        print(f"gamification_crawler green_challenges: {rg}")
    finally:
        conn.close()

if __name__ == "__main__":
    run()
