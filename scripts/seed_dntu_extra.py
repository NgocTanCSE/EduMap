# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

import psycopg2
import sys
import json
import os
import uuid
from datetime import datetime, timedelta
from dotenv import load_dotenv

load_dotenv(dotenv_path=os.path.join(os.path.dirname(__file__), '..', '.env'))

DB_CONFIG = {
    "host": os.getenv("DB_HOST", "localhost"),
    "port": os.getenv("DB_PORT", "5432"),
    "dbname": os.getenv("DB_DATABASE", "edumap_db"),
    "user": os.getenv("DB_USERNAME", "admin"),
    "password": os.getenv("DB_PASSWORD", "password123")
}

def seed_business_and_intern():
    import os as _os
    if _os.getenv("ALLOW_DEMO_SEED", "0") not in ("1", "true", "True"):
        print(
            "⛔ Bộ seed này tạo dữ liệu DEMO (học bổng/sự kiện/số liệu tự sinh).\n"
            "   Dữ liệu production phải đến từ crawler thật "
            "(scripts/run_feature_crawlers.sh) hoặc scripts/migrate_real_data.py.\n"
            "   Chỉ đặt ALLOW_DEMO_SEED=1 khi bạn thực sự muốn dữ liệu demo."
        )
        return

    conn = None
    try:
        conn = psycopg2.connect(**DB_CONFIG)
        cur = conn.cursor()

        print("Seeding Business Profiles around DNTU...")
        business_data = [
            ("Tập đoàn Amata City Biên Hòa", "Đơn vị quản lý KCN Amata, đối tác chiến lược của DNTU.", "Công nghiệp / Quản lý", "KCN Amata, Long Bình, Biên Hòa", "https://www.amata.com", "amata@example.com"),
            ("Nestlé Việt Nam (Nhà máy Amata)", "Tập đoàn thực phẩm và thức uống lớn nhất thế giới.", "Thực phẩm / FMCG", "Đường số 9, KCN Amata, Biên Hòa", "https://www.nestle.com.vn", "nestle@example.com"),
            ("Brother Industries Việt Nam", "Công ty Nhật Bản chuyên sản xuất máy in và thiết bị điện tử.", "Kỹ thuật / Điện tử", "Đường số 11, KCN Amata, Biên Hòa", "https://www.brother.com.vn", "brother@example.com"),
            ("Bayer Việt Nam", "Tập đoàn đa quốc gia trong lĩnh vực Chăm sóc sức khỏe và Nông nghiệp.", "Hóa học / Y tế", "KCN Amata, Long Bình, Biên Hòa", "https://www.bayer.com.vn", "bayer@example.com"),
            ("Kao Việt Nam", "Công ty sản xuất hàng tiêu dùng nổi tiếng từ Nhật Bản.", "Sản xuất / Marketing", "Đường số 10, KCN Amata, Biên Hòa", "https://www.kao.com/vn", "kao@example.com"),
        ]

        business_ids = []
        for name, desc, industry_val, addr, web, email in business_data:
            cur.execute("""
                INSERT INTO users (id, email, password_hash, full_name, role_id, status)
                VALUES (%s, %s, %s, %s, 6, 'active')
                ON CONFLICT (email) DO UPDATE SET full_name = EXCLUDED.full_name
                RETURNING id;
            """, (str(uuid.uuid4()), email, '$2b$10$8ihwHqyp8bj5.CUMXXZg8.hwiLZkTjHRs4B6JqBm8thI0IYaXMcVO', name))
            actual_user_id = cur.fetchone()[0]

            cur.execute("""
                INSERT INTO business_profiles (id, user_id, name, description, industry, address, website, is_verified)
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
                ON CONFLICT (name) DO UPDATE SET description = EXCLUDED.description, user_id = EXCLUDED.user_id
                RETURNING id;
            """, (str(uuid.uuid4()), actual_user_id, name, desc, industry_val, addr, web, True))
            business_ids.append(cur.fetchone()[0])

        print("Seeding Internship Opportunities for DNTU students...")
        intern_data = [
            (business_ids[0], "Thực tập sinh Quản lý Hạ tầng KCN", "Hỗ trợ giám sát vận hành hệ thống kỹ thuật tại KCN Amata.", "Engineering", ["CAD", "Project Management"]),
            (business_ids[1], "Nesternship 2026 - Supply Chain", "Chương trình thực tập chuyên nghiệp tại bộ phận Chuỗi cung ứng.", "Logistics", ["Excel", "Analytical Thinking"]),
            (business_ids[2], "Thực tập sinh Kỹ thuật Điện - Điện tử", "Tham gia bảo trì và vận hành dây chuyền sản xuất máy in.", "IT / Engineering", ["Electronic", "IoT"]),
            (business_ids[3], "Thực tập sinh Nghiên cứu Nông nghiệp", "Hỗ trợ thí nghiệm và phân tích dữ liệu nông nghiệp tại Lab.", "Science", ["Biology", "Data Analysis"]),
        ]

        expiry = datetime.now() + timedelta(days=60)
        for b_id, title, desc, category, skills in intern_data:
            cur.execute("""
                INSERT INTO internships (id, company_id, title, description, field, requirements, deadline, status)
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
                ON CONFLICT DO NOTHING;
            """, (str(uuid.uuid4()), b_id, title, desc, category, ", ".join(skills), expiry, "open"))

        print("Seeding DNTU Campus Events...")
        event_data = [
            ("DNTU Robotics Championship 2026", "Cuộc thi sáng tạo Robot dành cho sinh viên khối ngành kỹ thuật.", "Competition", "Nhà thi đấu DNTU"),
            ("Ngày hội Việc làm DNTU - Amata Job Fair", "Kết nối sinh viên với hơn 50 doanh nghiệp tại KCN Amata.", "Workshop", "Sân trung tâm DNTU"),
            ("Chiến dịch Mùa hè xanh 2026", "Hoạt động tình nguyện tại các xã vùng sâu vùng xa tỉnh Đồng Nai.", "Volunteer", "Tỉnh Đồng Nai"),
            ("Workshop: Kỹ năng viết CV và Phỏng vấn", "Hỗ trợ sinh viên cuối khóa chuẩn bị hành trang lập nghiệp.", "Workshop", "Hội trường G - DNTU"),
        ]

        event_start = datetime.now() + timedelta(days=15)
        for title, desc, e_type, loc in event_data:
            cur.execute("""
                INSERT INTO events (id, title, description, type, address, start_date, end_date, status)
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
                ON CONFLICT DO NOTHING;
            """, (str(uuid.uuid4()), title, desc, e_type, loc, event_start, event_start + timedelta(hours=4), "upcoming"))

        conn.commit()
        print("DNTU Business, Internships and Events data seeded successfully!")

    except Exception as e:
        print(f"Error seeding data: {e}")
        if conn:
            conn.rollback()
    finally:
        if 'cur' in locals() and cur:
            cur.close()
        if conn:
            conn.close()

if __name__ == "__main__":
    seed_business_and_intern()
