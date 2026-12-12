# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""Sinh MỘT file SQL để dán vào Supabase SQL Editor.

Vì sao cần: production (Supabase) lệch so với `schema.sql`:
  - thiếu 4 bảng: ai_conversations, ai_messages, cart_items, crawl_history
  - mentor_availabilities: các cột là TEXT (schema.sql ghi INTEGER/TIME/TIMESTAMPTZ)
  - user_events.id: TEXT, không có DEFAULT  → /api/analytics/track trả 500
  - flood_zones: cột tên "riskLevel" (camelCase), backend đọc `risk_level` → 500
  - KHÔNG có UNIQUE index nào ngoài PK → `ON CONFLICT (title)` fail
  - career_paths / mentor_availabilities / role_permissions bị nhân bản

File sinh ra gồm 3 phần:
  1. SỬA SCHEMA (tạo bảng thiếu, chuẩn hoá kiểu cột, thêm DEFAULT + UNIQUE)
  2. DỌN dữ liệu trùng + dữ liệu bịa
  3. SEED dữ liệu thật từ scripts/real_vn_data.py

Mọi INSERT dùng `WHERE NOT EXISTS` (không phụ thuộc UNIQUE index vừa tạo
trong cùng transaction), nên chạy lại bao nhiêu lần cũng an toàn.

Dùng: python3 scripts/export_production_sql.py
"""

import datetime
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "scripts"))

import real_vn_data as D  # noqa: E402

OUT = os.path.join(ROOT, "backend/src/database/migrations/seed_production.sql")
OUT_CLEANUP = os.path.join(
    ROOT, "backend/src/database/migrations/cleanup_production.sql"
)
TODAY = datetime.date.today().isoformat()


def q(value):
    if value is None:
        return "NULL"
    return "'" + str(value).replace("'", "''") + "'"


def j(value):
    """jsonb literal."""
    if value is None:
        return "NULL"
    if isinstance(value, str):
        try:
            json.loads(value)
            return q(value) + "::jsonb"
        except (json.JSONDecodeError, ValueError):
            return q(json.dumps(value, ensure_ascii=False)) + "::jsonb"
    return q(json.dumps(value, ensure_ascii=False)) + "::jsonb"


def text_array(value):
    """text[] literal (production: stem_labs.equipment, learning_materials.tags)."""
    if value is None:
        return "ARRAY[]::text[]"
    items = value
    if isinstance(value, str):
        try:
            items = json.loads(value)
        except (json.JSONDecodeError, ValueError):
            items = [value]
    if not isinstance(items, list):
        items = [items]
    if not items:
        return "ARRAY[]::text[]"
    return "ARRAY[" + ", ".join(q(str(i)) for i in items) + "]::text[]"


def point(lat, lng):
    if lat is None or lng is None:
        return "NULL"
    return f"ST_SetSRID(ST_MakePoint({lng}, {lat}), 4326)::geography"


def polygon(rings_json):
    geom = {"type": "Polygon", "coordinates": json.loads(rings_json)}
    return "ST_SetSRID(ST_GeomFromGeoJSON(" + q(json.dumps(geom)) + "), 4326)"


SCHEMA = r"""
-- ============================================================================
-- PHẦN 1 — SỬA SCHEMA PRODUCTION
-- Mỗi bước bọc trong DO ... EXCEPTION để một bước lỗi không chặn các bước sau
-- và không chặn PHẦN 2/3 (file KHÔNG bọc BEGIN/COMMIT toàn cục).
-- ============================================================================

-- 1A. Bốn bảng còn thiếu ------------------------------------------------------

DO $$
BEGIN
    CREATE TABLE IF NOT EXISTS ai_conversations (
        id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
        user_id UUID REFERENCES users(id) ON DELETE CASCADE,
        title VARCHAR(255),
        model VARCHAR(100),
        total_tokens INTEGER DEFAULT 0,
        context_summary TEXT,
        created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
    );
    CREATE INDEX IF NOT EXISTS idx_ai_conversations_user ON ai_conversations(user_id);
EXCEPTION WHEN others THEN
    RAISE WARNING 'ai_conversations: %', SQLERRM;
END $$;

DO $$
BEGIN
    CREATE TABLE IF NOT EXISTS ai_messages (
        id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
        conversation_id UUID REFERENCES ai_conversations(id) ON DELETE CASCADE,
        role VARCHAR(50),
        content TEXT NOT NULL,
        tokens INTEGER,
        used_sources JSONB,
        created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
    );
    CREATE INDEX IF NOT EXISTS idx_ai_messages_conversation ON ai_messages(conversation_id, created_at);
EXCEPTION WHEN others THEN
    RAISE WARNING 'ai_messages: %', SQLERRM;
END $$;

-- cart_items: toàn bộ TEXT, KHÔNG FOREIGN KEY.
-- Production `products`/`business_services` là TEXT và không có PRIMARY KEY nên
-- Postgres từ chối FK ("there is no unique constraint matching given keys").
-- Backend (`business.rs`) bind chuỗi vào "userId"/"productId" → TEXT là khớp.
DO $$
BEGIN
    CREATE TABLE IF NOT EXISTS cart_items (
        "id" TEXT PRIMARY KEY DEFAULT gen_random_uuid()::text,
        "userId" TEXT NOT NULL,
        "productId" TEXT,
        "serviceId" TEXT,
        "quantity" INTEGER NOT NULL DEFAULT 1,
        "created_at" TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        "updated_at" TIMESTAMPTZ NOT NULL DEFAULT NOW()
    );
    CREATE INDEX IF NOT EXISTS idx_cart_items_user ON cart_items("userId");
EXCEPTION WHEN others THEN
    RAISE WARNING 'cart_items: %', SQLERRM;
END $$;

DO $$
BEGIN
    CREATE TABLE IF NOT EXISTS crawl_history (
        id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
        crawl_type VARCHAR(50) NOT NULL,
        status VARCHAR(50) NOT NULL,
        records_added INTEGER DEFAULT 0,
        records_updated INTEGER DEFAULT 0,
        records_deleted INTEGER DEFAULT 0,
        errors INTEGER DEFAULT 0,
        error_message TEXT,
        duration_seconds INTEGER,
        triggered_by VARCHAR(255),
        is_automatic BOOLEAN DEFAULT FALSE,
        started_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
        completed_at TIMESTAMPTZ
    );
    CREATE INDEX IF NOT EXISTS idx_crawl_history_type ON crawl_history(crawl_type);
EXCEPTION WHEN others THEN
    RAISE WARNING 'crawl_history: %', SQLERRM;
END $$;

-- 1A2. stem_lab_bookings — lịch đặt thiết bị STEM ghi thật vào DB ------------

DO $$
BEGIN
    CREATE TABLE IF NOT EXISTS stem_lab_bookings (
        id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
        lab_id UUID NOT NULL REFERENCES stem_labs(id) ON DELETE CASCADE,
        user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        equipment_name TEXT NOT NULL,
        start_time TIMESTAMPTZ NOT NULL,
        end_time TIMESTAMPTZ NOT NULL,
        status VARCHAR(50) NOT NULL DEFAULT 'pending',
        note TEXT,
        created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
    );
    CREATE INDEX IF NOT EXISTS idx_stem_lab_bookings_lab_start
        ON stem_lab_bookings(lab_id, start_time);
    CREATE INDEX IF NOT EXISTS idx_stem_lab_bookings_user
        ON stem_lab_bookings(user_id);
    CREATE INDEX IF NOT EXISTS idx_stem_lab_bookings_status
        ON stem_lab_bookings(status);
EXCEPTION WHEN others THEN
    RAISE WARNING 'stem_lab_bookings: %', SQLERRM;
END $$;

-- 1B. mentor_availabilities: TEXT -> kiểu đúng -------------------------------

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='mentor_availabilities'
                 AND column_name='day_of_week' AND data_type='text') THEN
        ALTER TABLE mentor_availabilities
            ALTER COLUMN day_of_week TYPE INTEGER USING day_of_week::integer;
    END IF;
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='mentor_availabilities'
                 AND column_name='start_time' AND data_type='text') THEN
        ALTER TABLE mentor_availabilities
            ALTER COLUMN start_time TYPE TIME USING start_time::time;
    END IF;
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='mentor_availabilities'
                 AND column_name='end_time' AND data_type='text') THEN
        ALTER TABLE mentor_availabilities
            ALTER COLUMN end_time TYPE TIME USING end_time::time;
    END IF;
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='mentor_availabilities'
                 AND column_name='is_active' AND data_type='integer') THEN
        ALTER TABLE mentor_availabilities ALTER COLUMN is_active DROP DEFAULT;
        ALTER TABLE mentor_availabilities
            ALTER COLUMN is_active TYPE BOOLEAN USING (is_active <> 0);
    END IF;
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='mentor_availabilities'
                 AND column_name='created_at' AND data_type='text') THEN
        ALTER TABLE mentor_availabilities
            ALTER COLUMN created_at TYPE TIMESTAMPTZ USING created_at::timestamptz;
    END IF;
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='mentor_availabilities'
                 AND column_name='updated_at' AND data_type='text') THEN
        ALTER TABLE mentor_availabilities
            ALTER COLUMN updated_at TYPE TIMESTAMPTZ USING updated_at::timestamptz;
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'mentor_availabilities types: %', SQLERRM;
END $$;

DO $$
DECLARE id_type TEXT;
BEGIN
    SELECT data_type INTO id_type FROM information_schema.columns
     WHERE table_schema='public' AND table_name='mentor_availabilities'
       AND column_name='id';
    IF id_type = 'uuid' THEN
        ALTER TABLE mentor_availabilities ALTER COLUMN id SET DEFAULT uuid_generate_v4();
    ELSE
        ALTER TABLE mentor_availabilities ALTER COLUMN id SET DEFAULT gen_random_uuid()::text;
    END IF;
    ALTER TABLE mentor_availabilities ALTER COLUMN is_active SET DEFAULT TRUE;
    ALTER TABLE mentor_availabilities ALTER COLUMN created_at SET DEFAULT NOW();
    ALTER TABLE mentor_availabilities ALTER COLUMN updated_at SET DEFAULT NOW();
EXCEPTION WHEN others THEN
    RAISE WARNING 'mentor_availabilities defaults: %', SQLERRM;
END $$;

-- 1C. user_events.id: TEXT + DEFAULT -----------------------------------------

DO $$
DECLARE id_type TEXT;
BEGIN
    SELECT data_type INTO id_type FROM information_schema.columns
     WHERE table_schema='public' AND table_name='user_events' AND column_name='id';
    IF id_type = 'uuid' THEN
        ALTER TABLE user_events ALTER COLUMN id SET DEFAULT uuid_generate_v4();
    ELSE
        ALTER TABLE user_events ALTER COLUMN id SET DEFAULT gen_random_uuid()::text;
    END IF;
    ALTER TABLE user_events ALTER COLUMN created_at SET DEFAULT NOW();
EXCEPTION WHEN others THEN
    RAISE WARNING 'user_events defaults: %', SQLERRM;
END $$;

-- 1D. DEFAULT id cho bảng uuid (khoá chính) ----------------------------------

DO $$
DECLARE t TEXT;
BEGIN
    FOREACH t IN ARRAY ARRAY[
        'scholarships','internships','opportunities','events','hackathons',
        'learning_materials','stem_labs','green_challenges','summer_campaigns',
        'donation_campaigns','groups','learning_spots','flood_zones',
        'posts','comments','badges'
    ] LOOP
        IF EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema='public' AND table_name=t
              AND column_name='id' AND data_type='uuid'
        ) THEN
            EXECUTE format('ALTER TABLE %I ALTER COLUMN id SET DEFAULT uuid_generate_v4()', t);
        END IF;
    END LOOP;
EXCEPTION WHEN others THEN
    RAISE WARNING 'uuid defaults: %', SQLERRM;
END $$;

-- 1E. flood_zones: chuẩn hoá camelCase -> snake_case (chỉ khi còn camelCase) --

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='flood_zones'
                 AND column_name='riskLevel') THEN
        ALTER TABLE flood_zones RENAME COLUMN "riskLevel" TO risk_level;
    END IF;
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='flood_zones'
                 AND column_name='createdAt') THEN
        ALTER TABLE flood_zones RENAME COLUMN "createdAt" TO created_at;
    END IF;
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='flood_zones'
                 AND column_name='updatedAt') THEN
        ALTER TABLE flood_zones RENAME COLUMN "updatedAt" TO updated_at;
    END IF;
    ALTER TABLE flood_zones ADD COLUMN IF NOT EXISTS risk_level VARCHAR(50);
    UPDATE flood_zones SET risk_level = 'seasonal' WHERE risk_level IS NULL;
    ALTER TABLE flood_zones ALTER COLUMN risk_level SET DEFAULT 'seasonal';
EXCEPTION WHEN others THEN
    RAISE WARNING 'flood_zones snake_case: %', SQLERRM;
END $$;

-- 1E2. user_events.metadata: JSONB -> TEXT (production thực tế là TEXT) -------
-- Backend bind chuỗi JSON vào cột này; production là TEXT nên `$3::jsonb` sẽ
-- lỗi. Chuẩn hoá về TEXT để khớp production và code Rust.

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='user_events'
                 AND column_name='metadata' AND data_type='jsonb') THEN
        ALTER TABLE user_events ALTER COLUMN metadata DROP DEFAULT;
        ALTER TABLE user_events ALTER COLUMN metadata TYPE TEXT USING metadata::text;
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'normalize user_events.metadata: %', SQLERRM;
END $$;

-- 1F. Chuẩn hoá 3 cột mảng về đúng kiểu production ---------------------------
-- `learning_materials.tags` và `stem_labs.equipment` là TEXT[] trên production,
-- còn `learning_spots.amenities` là JSONB. `schema.sql` khai ngược lại ở 2 chỗ
-- đầu, nên file seed chỉ chạy được khi kiểu đã thống nhất. Chuyển nếu cần.

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='learning_materials'
                 AND column_name='tags' AND data_type='jsonb') THEN
        ALTER TABLE learning_materials ADD COLUMN IF NOT EXISTS tags_tmp TEXT[];
        UPDATE learning_materials SET tags_tmp = CASE
            WHEN tags IS NULL THEN ARRAY[]::text[]
            WHEN jsonb_typeof(tags) = 'array'
                THEN (SELECT COALESCE(array_agg(e), ARRAY[]::text[]) FROM jsonb_array_elements_text(tags) e)
            ELSE ARRAY[tags #>> '{}']
        END;
        ALTER TABLE learning_materials DROP COLUMN tags;
        ALTER TABLE learning_materials RENAME COLUMN tags_tmp TO tags;
        ALTER TABLE learning_materials ALTER COLUMN tags SET DEFAULT '{}'::text[];
        ALTER TABLE learning_materials ALTER COLUMN tags SET NOT NULL;
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'normalize learning_materials.tags: %', SQLERRM;
END $$;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='stem_labs'
                 AND column_name='equipment' AND data_type='jsonb') THEN
        ALTER TABLE stem_labs ADD COLUMN IF NOT EXISTS equipment_tmp TEXT[];
        UPDATE stem_labs SET equipment_tmp = CASE
            WHEN equipment IS NULL THEN ARRAY[]::text[]
            WHEN jsonb_typeof(equipment) = 'array'
                THEN (SELECT COALESCE(array_agg(e), ARRAY[]::text[]) FROM jsonb_array_elements_text(equipment) e)
            ELSE ARRAY[equipment #>> '{}']
        END;
        ALTER TABLE stem_labs DROP COLUMN equipment;
        ALTER TABLE stem_labs RENAME COLUMN equipment_tmp TO equipment;
        ALTER TABLE stem_labs ALTER COLUMN equipment SET DEFAULT '{}'::text[];
        ALTER TABLE stem_labs ALTER COLUMN equipment SET NOT NULL;
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'normalize stem_labs.equipment: %', SQLERRM;
END $$;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='learning_spots'
                 AND column_name='amenities' AND data_type='ARRAY') THEN
        ALTER TABLE learning_spots
            ALTER COLUMN amenities DROP DEFAULT,
            ALTER COLUMN amenities TYPE JSONB
                USING COALESCE(to_jsonb(amenities), '[]'::jsonb);
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'normalize learning_spots.amenities: %', SQLERRM;
END $$;

-- 1G. cart_items: chuẩn hoá về TEXT -----------------------------------------
-- Production tạo bảng này dạng TEXT (không FK). Nếu DB nào đã có cart_items với
-- cột uuid (ví dụ được tạo từ schema.sql), backend bind chuỗi vào "userId" sẽ
-- lỗi `uuid = text`. Chuyển các cột id về TEXT cho khớp.

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='cart_items'
                 AND column_name='userId' AND data_type='uuid') THEN
        -- FK thật trên production có tên kiểu `cart_items_userId_fkey`,
        -- nhưng schema.sql tự sinh tên khác → xoá mọi FK của bảng, không đoán tên.
        ALTER TABLE cart_items DROP CONSTRAINT IF EXISTS cart_items_pkey;
        DELETE FROM cart_items;
        ALTER TABLE cart_items
            DROP COLUMN IF EXISTS "userId" CASCADE,
            DROP COLUMN IF EXISTS "productId" CASCADE,
            DROP COLUMN IF EXISTS "serviceId" CASCADE;
        ALTER TABLE cart_items ADD COLUMN "userId" TEXT NOT NULL DEFAULT '';
        ALTER TABLE cart_items ADD COLUMN "productId" TEXT;
        ALTER TABLE cart_items ADD COLUMN "serviceId" TEXT;
        ALTER TABLE cart_items ALTER COLUMN id DROP DEFAULT;
        ALTER TABLE cart_items ALTER COLUMN id TYPE TEXT USING id::text;
        ALTER TABLE cart_items ALTER COLUMN id SET DEFAULT gen_random_uuid()::text;
        ALTER TABLE cart_items ALTER COLUMN "userId" DROP DEFAULT;
        CREATE INDEX IF NOT EXISTS idx_cart_items_user ON cart_items("userId");
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'normalize cart_items: %', SQLERRM;
END $$;

-- 1G2. Cột liên hệ POI — Overpass trả sẵn website/phone/opening_hours -------
-- `map_points` đã có district/province; `locations` thì chưa. Mọi cột nullable,
-- crawler chỉ ghi khi tag OSM có giá trị.

DO $$
BEGIN
    ALTER TABLE map_points ADD COLUMN IF NOT EXISTS website TEXT;
    ALTER TABLE map_points ADD COLUMN IF NOT EXISTS phone TEXT;
    ALTER TABLE map_points ADD COLUMN IF NOT EXISTS opening_hours TEXT;
    ALTER TABLE map_points ADD COLUMN IF NOT EXISTS wikidata TEXT;
    ALTER TABLE map_points ADD COLUMN IF NOT EXISTS verification JSONB;
    RAISE NOTICE 'map_points: cột website/phone/opening_hours/wikidata/verification sẵn sàng';
EXCEPTION WHEN others THEN
    RAISE WARNING 'map_points contact columns: %', SQLERRM;
END $$;

DO $$
BEGIN
    ALTER TABLE locations ADD COLUMN IF NOT EXISTS website TEXT;
    ALTER TABLE locations ADD COLUMN IF NOT EXISTS phone TEXT;
    ALTER TABLE locations ADD COLUMN IF NOT EXISTS opening_hours TEXT;
    ALTER TABLE locations ADD COLUMN IF NOT EXISTS district VARCHAR(100);
    ALTER TABLE locations ADD COLUMN IF NOT EXISTS province VARCHAR(100);
    ALTER TABLE locations ADD COLUMN IF NOT EXISTS wikidata TEXT;
    ALTER TABLE locations ADD COLUMN IF NOT EXISTS verification JSONB;
    RAISE NOTICE 'locations: cột website/phone/opening_hours/district/province/wikidata/verification sẵn sàng';
EXCEPTION WHEN others THEN
    RAISE WARNING 'locations contact columns: %', SQLERRM;
END $$;
"""

# Phần DỌN DỮ LIỆU (1H–1N) — tách riêng để `crawl-nightly.yml` chạy hằng đêm,
# không phải chạy tay. Không đụng tới schema (1A–1G).
CLEANUP = r"""-- ============================================================================
-- PHẦN DỌN DỮ LIỆU (chạy hằng đêm trên production, idempotent)
-- Mỗi bước trong DO ... EXCEPTION nên một bước lỗi không chặn bước khác.
-- ============================================================================

-- 1H. Dọn bản ghi trùng (seed chạy nhiều lần trước khi có UNIQUE) -------------

DO $$
BEGIN
    DELETE FROM career_paths a USING career_paths b
     WHERE a.ctid < b.ctid AND a.title = b.title;
EXCEPTION WHEN others THEN
    RAISE WARNING 'dedupe career_paths: %', SQLERRM;
END $$;

DO $$
BEGIN
    DELETE FROM mentor_availabilities a USING mentor_availabilities b
     WHERE a.ctid < b.ctid AND a.mentor_id = b.mentor_id
       AND a.day_of_week = b.day_of_week AND a.start_time = b.start_time;
EXCEPTION WHEN others THEN
    RAISE WARNING 'dedupe mentor_availabilities: %', SQLERRM;
END $$;

DO $$
BEGIN
    DELETE FROM role_permissions a USING role_permissions b
     WHERE a.ctid < b.ctid AND a.role_id = b.role_id AND a.permission_id = b.permission_id;
EXCEPTION WHEN others THEN
    RAISE WARNING 'dedupe role_permissions: %', SQLERRM;
END $$;

-- 1I. UNIQUE index cho các bảng seed bằng ON CONFLICT -----------------------

DO $$ BEGIN CREATE UNIQUE INDEX IF NOT EXISTS uq_scholarships_title ON scholarships(title); EXCEPTION WHEN others THEN RAISE WARNING 'uq_scholarships_title: %', SQLERRM; END $$;
DO $$ BEGIN CREATE UNIQUE INDEX IF NOT EXISTS uq_career_paths_title ON career_paths(title); EXCEPTION WHEN others THEN RAISE WARNING 'uq_career_paths_title: %', SQLERRM; END $$;
DO $$ BEGIN CREATE UNIQUE INDEX IF NOT EXISTS uq_badges_name ON badges(name); EXCEPTION WHEN others THEN RAISE WARNING 'uq_badges_name: %', SQLERRM; END $$;
DO $$ BEGIN CREATE UNIQUE INDEX IF NOT EXISTS uq_mentor_avail_slot ON mentor_availabilities(mentor_id, day_of_week, start_time); EXCEPTION WHEN others THEN RAISE WARNING 'uq_mentor_avail_slot: %', SQLERRM; END $$;
DO $$ BEGIN CREATE UNIQUE INDEX IF NOT EXISTS uq_role_permissions_pair ON role_permissions(role_id, permission_id); EXCEPTION WHEN others THEN RAISE WARNING 'uq_role_permissions_pair: %', SQLERRM; END $$;

-- 1J. Xoá nội dung bịa (§26 — chỉ giữ dòng có "Nguồn chính thức") ------------

DO $$
BEGIN
    DELETE FROM green_challenges
     WHERE description NOT LIKE '%Nguồn chính thức%'
       AND title IN ('Trồng cây xanh', 'Ngày hội đi bộ xanh',
                     'Chương trình tái chế rác thải');
EXCEPTION WHEN others THEN
    RAISE WARNING 'clean green_challenges: %', SQLERRM;
END $$;

-- 1K. Dọn ghim wifi rác (§30/§26) -------------------------------------------
-- `crawlers/overpass_seed.py` cũ phân loại MỌI amenity lạ thành "wifi" nên
-- khách sạn / quán bar / nhà hàng / tiệm sửa xe có internet_access=wlan đều lên
-- bản đồ như trạm wifi học tập. Phải dọn ở CẢ HAI bảng:
--   * `locations`   (category_id=6) — nguồn của /api/wifi/locations
--   * `map_points`  (type_id=6)    — nguồn của /api/map/pois + map/stats
-- Tiêu chí giữ: tên thuộc nơi học tập, hoặc description do crawler wifi thật
-- viết (không phải câu mặc định "Quán/cafe có wifi — internet: …").
-- Không xoá dòng người dùng tạo (created_by IS NOT NULL).

DO $$
DECLARE n int;
BEGIN
    DELETE FROM locations
     WHERE category_id = 6
       AND created_by IS NULL
       AND COALESCE(description, '') LIKE 'Quán/cafe có wifi%';
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'locations: removed % generic cafe-wifi rows', n;

    -- Còn lại: xoá theo tên rác (khách sạn/bar/nhà hàng/tiệm/bán lẻ…)
    DELETE FROM locations
     WHERE category_id = 6
       AND created_by IS NULL
       AND LOWER(COALESCE(name, '')) ~
           '(khách sạn|hotel|hostel|nhà nghỉ|nhà khách|resort|homestay|quán bar|bar |nightclub|pub |nhà hàng|quán ăn|quán cơm|bún |phở |hải sản|bbq|quán nhậu|sumo|sửa xe|tạp hóa|tạp hoá|spa|thẩm mỹ|in nhanh|ô tô|nhà trọ|winmart|minimart|lotteria|circle k|ministop|co\.op|siêu thị|chợ|mart|thế giới di động|điện máy|fpt shop|viện|phòng khám|nha khoa|tiệm bánh|tiệm|hải sản|am thực|ẩm thực|hoa tươi|chăm sóc)';
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'locations: removed % junk-by-name rows', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'clean junk wifi (locations): %', SQLERRM;
END $$;

DO $$
DECLARE n int;
BEGIN
    DELETE FROM map_points
     WHERE type_id = 6
       AND deleted_at IS NULL
       AND created_by IS NULL
       AND COALESCE(description, '') LIKE 'Quán/cafe có wifi%';
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'map_points: removed % generic cafe-wifi rows', n;

    DELETE FROM map_points
     WHERE type_id = 6
       AND deleted_at IS NULL
       AND created_by IS NULL
       AND LOWER(COALESCE(name, '')) ~
           '(khách sạn|hotel|hostel|nhà nghỉ|nhà khách|resort|homestay|quán bar|bar |nightclub|pub |nhà hàng|quán ăn|quán cơm|bún |phở |hải sản|bbq|quán nhậu|sumo|sửa xe|tạp hóa|tạp hoá|spa|thẩm mỹ|in nhanh|ô tô|nhà trọ|winmart|minimart|lotteria|circle k|ministop|co\.op|siêu thị|chợ|mart|thế giới di động|điện máy|fpt shop|viện|phòng khám|nha khoa|tiệm bánh|tiệm|hải sản|am thực|ẩm thực|hoa tươi|chăm sóc)';
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'map_points: removed % junk-by-name rows', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'clean junk wifi (map_points): %', SQLERRM;
END $$;

-- 1K1. Xoá wifi legacy từ `seed_crawled_data.sql` (§42) ----------------------
-- 12 dòng "wifi_park" / "wifi_transport" / "wifi_mall"… được seed cũ ghi vào
-- `locations` với description = mã loại (không có "Nguồn chính thức", không
-- toạ độ thật đáng tin). Chúng khiến map/pois đếm 22 wifi trong khi panel đếm 10.
-- Chỉ xoá dòng crawler/seed (created_by IS NULL); giữ dòng người dùng tạo.

DO $$
DECLARE n int;
BEGIN
    DELETE FROM locations
     WHERE created_by IS NULL
       AND TRIM(COALESCE(description, '')) ~ '^wifi_[a-z_]+$';
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'locations: removed % legacy wifi_* rows', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'clean legacy wifi rows: %', SQLERRM;
END $$;

DO $$
DECLARE n int;
BEGIN
    DELETE FROM map_points
     WHERE created_by IS NULL
       AND deleted_at IS NULL
       AND TRIM(COALESCE(description, '')) ~ '^wifi_[a-z_]+$';
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'map_points: removed % legacy wifi_* rows', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'clean legacy wifi rows (map_points): %', SQLERRM;
END $$;

-- 1K2. Dedupe `locations` trùng tên + toạ độ (§42) --------------------------
-- Xoá dòng trùng do crawl/seed nhiều lần trước khi có UNIQUE; giữ 1 dòng
-- (ưu tiên dòng có created_by — dữ liệu người dùng — rồi tới created_at sớm).

DO $$
DECLARE n int;
BEGIN
    DELETE FROM locations a USING locations b
     WHERE a.ctid > b.ctid
       AND LOWER(a.name) = LOWER(b.name)
       AND ST_DWithin(a.coordinates, b.coordinates, 30)
       AND a.created_by IS NULL;
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'locations: removed % duplicate name+coord rows', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'dedupe locations: %', SQLERRM;
END $$;

DO $$
DECLARE n int;
BEGIN
    DELETE FROM map_points a USING map_points b
     WHERE a.ctid > b.ctid
       AND LOWER(a.name) = LOWER(b.name)
       AND ST_DWithin(a.location::geometry, b.location::geometry, 30)
       AND a.created_by IS NULL;
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'map_points: removed % duplicate name+coord rows', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'dedupe map_points: %', SQLERRM;
END $$;

-- Dedupe chiến dịch xanh / hè trùng tiêu đề (seed chạy nhiều lần), rồi mới tạo
-- UNIQUE index để `ON CONFLICT (title)` của crawler hoạt động.
DO $$
DECLARE n int;
BEGIN
    DELETE FROM green_challenges a USING green_challenges b
     WHERE a.ctid > b.ctid AND a.title = b.title;
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'green_challenges: removed % duplicate rows', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'dedupe green_challenges: %', SQLERRM;
END $$;

DO $$
BEGIN
    CREATE UNIQUE INDEX IF NOT EXISTS uq_green_challenges_title
        ON green_challenges(title);
EXCEPTION WHEN others THEN
    RAISE WARNING 'uq_green_challenges_title: %', SQLERRM;
END $$;

-- 1M. Xử lý trùng lặp `resources` (seed 2 lần) -------------------------------
-- `re-res-00x` là id cố định trong file seed cũ → chạy lại sinh dòng thứ hai.
-- `resources` không có PRIMARY KEY trên production nên cần dedupe theo title.

DO $$
DECLARE removed int;
BEGIN
    DELETE FROM resources a USING resources b
     WHERE a.ctid < b.ctid AND a.title = b.title;
    GET DIAGNOSTICS removed = ROW_COUNT;
    RAISE NOTICE 'removed % duplicate resources', removed;
EXCEPTION WHEN others THEN
    RAISE WARNING 'dedupe resources: %', SQLERRM;
END $$;

-- 1N. Bổ sung toạ độ còn thiếu cho chiến dịch quyên góp ----------------------
-- `location_point` NULL khiến 7 chiến dịch không có ghim trên bản đồ.

-- §43: dự án chỉ phục vụ Thành phố Đồng Nai, nên mọi chiến dịch quyên góp được
-- neo về điểm hoạt động trong tỉnh (Biên Hòa / Thủ Dầu Một / Vũng Tàu) thay vì
-- trụ sở Hà Nội / TP.HCM như trước. Ghi đè khi point đang NULL hoặc nằm NGOÀI
-- ranh giới tỉnh (đa giác nhúng ở backend; ở SQL dùng bbox rộng + danh sách toạ
-- độ cũ để nhận diện dòng sai).

DO $$
DECLARE pair RECORD;
BEGIN
    FOR pair IN SELECT * FROM (VALUES
        ('Operation Smile Vietnam%',        106.8475, 10.9423),
        ('Saigon Children%',                106.8475, 10.9423),
        ('Chương trình Sóng và máy tính%',  106.8427, 10.9574),
        ('Blue Dragon%',                    106.8427, 10.9574),
        ('Quỹ Vì trẻ em Việt Nam%',         106.8427, 10.9574),
        ('Quỹ Tấm lòng Việt%',              106.8427, 10.9574),
        ('Quỹ Cứu trợ Trung ương%',         106.8427, 10.9574)
    ) AS v(pattern, lng, lat)
    LOOP
        UPDATE donation_campaigns
           SET location_point = ST_SetSRID(ST_MakePoint(pair.lng, pair.lat), 4326)::geography
         WHERE title LIKE pair.pattern
           AND (location_point IS NULL
                OR ST_Y(location_point::geometry) < 10.32
                OR ST_Y(location_point::geometry) > 11.56
                OR ST_X(location_point::geometry) < 106.36
                OR ST_X(location_point::geometry) > 107.56);
    END LOOP;
    -- Còn lại: đặt ở Biên Hòa thay vì NULL
    UPDATE donation_campaigns
       SET location_point = ST_SetSRID(ST_MakePoint(106.8427, 10.9574), 4326)::geography
     WHERE location_point IS NULL;
EXCEPTION WHEN others THEN
    RAISE WARNING 'backfill donation location_point: %', SQLERRM;
END $$;

-- 1O. Xoá tin **tường thuật** lọt vào bảng jobs/hackathons -------------------
-- Google News trả cả bài báo *về* thị trường lao động / lễ trao giải, không chỉ
-- tin mời nộp hồ sơ. Bản đồ vẽ chúng thành ghim "việc làm" và người dùng thấy
-- một tin tức nằm trên bản đồ cơ hội (§26). Ở đây xoá những dòng do crawler tạo
-- (description có "Nguồn chính thức:") mà tiêu đề là tin tường thuật; dữ liệu
-- người dùng đăng và các dòng seed curated không có marker nên được giữ.
-- `news_sources.classify()` đã chặn ở nguồn từ đợt này; phần này dọn dữ liệu cũ.

DO $$
DECLARE n int;
BEGIN
    DELETE FROM jobs
     WHERE COALESCE(description, '') LIKE '%Nguồn chính thức:%'
       AND (
            LOWER(title) ~ '(nhu cầu|thị trường|đối thoại|tư vấn|giải quyết việc làm|khảo sát|sôi động|sôi nổi|khởi sắc|kết nối việc làm|ngày hội việc làm|sàn giao dịch|cơ hội việc làm|thực trạng|nhìn lại|bài học|bài toán|biên chế|quy định|hướng dẫn|chính sách|lừa đảo|hối lộ|khởi kiện|án phạt|bảo hiểm thất nghiệp|xuất khẩu lao động|kiểm kê|đề thi|được quyền|vì sao|dự kiến|tăng cường|tăng cao|biến mất|tạo việc làm|tăng tốc|thuê giáo viên|các doanh nghiệp|nhiều doanh nghiệp|doanh nghiệp trên địa bàn|trên địa bàn|tăng tuyển dụng|giảm tuyển dụng|tuyển dụng tăng|nhu cầu tuyển|nhu cầu lao động|cần khoảng|thiếu hụt|thiếu lao động|sau lễ|sau tết|bức tranh|điểm sáng|dự báo|xu hướng)'
            OR LOWER(title) !~ '(thông báo tuyển dụng|tuyển dụng viên chức|tuyển dụng lao động|tuyển dụng nhân sự|tuyển dụng nhân lực|tuyển dụng nhân viên|tuyển dụng giáo viên|tuyển dụng giảng viên|tuyển dụng cán bộ|tuyển dụng công chức|tuyển nhân viên|tuyển giáo viên|tuyển lao động|tuyển gấp|cần tuyển|đang tuyển|chiêu mộ|mời ứng tuyển|nhận hồ sơ)'
       );
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'jobs: removed % news-report rows', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'clean news-report jobs: %', SQLERRM;
END $$;

DO $$
DECLARE n int;
BEGIN
    DELETE FROM hackathons
     WHERE COALESCE(description, '') LIKE '%Nguồn chính thức:%'
       AND (
            -- 1. Tin tường thuật / cuộc thi ngoài giáo dục: loại thẳng.
            LOWER(title) ~ '(đoạt giải|giành giải|trao giải|vinh danh|đạt giải|giải nhất|giải nhì|giải ba|giải tư|huy chương|vô địch|quán quân|chung kết|lộ diện|chân dung|gặp gỡ|thắng kiện|xuất sắc|thí sinh|công bố|hé lộ|dấu ấn|tôn vinh|toàn cảnh|nhìn lại|vì sao|hành trình|câu hỏi|đề thi|nữ sinh|nam sinh|cô giáo|cô gái|chàng trai|giáo sư|nữ tiến sĩ|ca sĩ|siêu mẫu|đường lên đỉnh|đội thi|tuần thi|tổng kết|kết quả|bế mạc|trao thưởng|giọng hát|ca hát|thi hát|hát hay|âm nhạc|nhiếp ảnh|thi ảnh|ảnh đẹp|giáng sinh|viết thư upu|hoa hậu|người đẹp|sắc đẹp|thời trang|khiêu vũ|nấu ăn|vẽ tranh|hội họa|văn nghệ|thể thao|bóng đá|marathon|tốt nghiệp|tuyển sinh|đánh giá năng lực|điểm chuẩn|tuyển dụng|công chức|viên chức|tranh tài|ngày hội sáng tạo|bổ ích|hấp dẫn|sáng tác|văn học|lý luận chính trị)'
            -- 2. Thi trắc nghiệm tìm hiểu pháp luật/nghị quyết/công vụ: loại, trừ
            --    khi tiêu đề nêu một cuộc thi kỹ thuật thật.
            OR (
                LOWER(title) ~ '(cuộc thi trực tuyến|thi trực tuyến|tìm hiểu pháp luật|tìm hiểu nghị quyết|nghị quyết|công vụ|kỹ năng số|công dân số|tiêu chuẩn hóa|năng suất chất lượng|đối ngoại nhân dân|vươn mình|tìm hiểu về)'
                AND LOWER(title) !~ '(hackathon|lập trình|robotics|robot|stem|trí tuệ nhân tạo|data science|khoa học kỹ thuật)'
            )
            -- 3. "50 đội tham gia …" — con số + động từ tham gia = bài tường thuật.
            OR (
                LOWER(title) ~ '\d[\d.,]*\s*(đội|thí sinh|học sinh|sinh viên|bài thi|tác phẩm|trường)\s+(tham gia|tranh tài|dự thi|góp mặt)'
                AND LOWER(title) !~ '(hackathon|lập trình|robotics|robot|stem|trí tuệ nhân tạo|data science|khoa học kỹ thuật)'
            )
            -- 4. Không có cụm mời tham gia nào → không phải tin mời dự thi.
            OR LOWER(title) !~ '(phát động|khởi động|khởi tranh|mời tham gia|mở đơn|đăng ký dự thi|nhận bài thi|bắt đầu nhận|tổ chức cuộc thi|sân chơi|dự thi)'
       )
       -- Giữ các cuộc thi curated trong `real_vn_data.HACKATHONS`: chúng cũng
       -- mang marker `Nguồn chính thức:` (do seed thêm) và tiêu đề không có cụm
       -- "phát động"/"mở đơn", nên nếu chỉ dựa vào 2 điều kiện trên thì cleanup
       -- xoá luôn cuộc thi thật. Danh sách dưới đây sinh từ chính seed.
       AND LOWER(title) NOT IN (__CURATED_HACKATHON_TITLES__);
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'hackathons: removed % award-news rows', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'clean award-news hackathons: %', SQLERRM;
END $$;

-- 1P. Gộp bản đăng lại của cùng một cuộc thi ------------------------------------
-- Google News liệt kê cùng một thông báo một lần cho mỗi toà soạn, và mỗi xã
-- phường đăng lại nguyên văn. `competition_title()` bóc hậu tố " - <toà soạn>"
-- khi ghi dòng mới; phần này dọn các dòng cũ còn mang hậu tố, giữ bản có tiêu đề
-- ngắn nhất (tiêu đề đã chuẩn hoá), xoá các bản trùng (§26).
DO $$
DECLARE n int;
BEGIN
    DELETE FROM hackathons h
     USING hackathons keep
     WHERE h.id <> keep.id
       AND COALESCE(h.description, '') LIKE '%Nguồn chính thức:%'
       AND COALESCE(keep.description, '') LIKE '%Nguồn chính thức:%'
       AND LOWER(REGEXP_REPLACE(h.title, '\s+[-–—|]\s+[^-–—|]{2,60}$', ''))
         = LOWER(REGEXP_REPLACE(keep.title, '\s+[-–—|]\s+[^-–—|]{2,60}$', ''))
       AND LENGTH(keep.title) < LENGTH(h.title);
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'hackathons: merged % republished rows', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'merge republished hackathons: %', SQLERRM;
END $$;

-- 1P2. Cứu giờ mở cửa khỏi mô tả cũ trước khi 1Q cắt nó đi --------------------
-- Dữ liệu crawl trước đây nhét "giờ mở cửa: Mo-Su 07:00-22:00" vào description;
-- sau 1Q câu đó bị bỏ và giờ mở cửa mất hẳn. Bước này bê nó sang cột riêng
-- `opening_hours` (crawler mới ghi thẳng vào cột này).

DO $$
DECLARE n int;
BEGIN
    WITH parsed AS (
        SELECT p.id,
               btrim(substring(p.description from 'gi[oờ] m[oở] c[ửu]a:\s*([^·—]+)')) AS hours
          FROM map_points p
         WHERE COALESCE(p.opening_hours, '') = ''
           AND p.description ~* 'gi[oờ] m[oở] c[ửu]a:\s*\S'
           AND COALESCE(p.created_by::text, '') = ''
    )
    UPDATE map_points mp
       SET opening_hours = left(parsed.hours, 120)
      FROM parsed
     WHERE mp.id = parsed.id AND COALESCE(parsed.hours, '') <> '';
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'map_points: recovered % opening hours', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'recover map_points opening_hours: %', SQLERRM;
END $$;

DO $$
DECLARE n int;
BEGIN
    WITH parsed AS (
        SELECT l.id,
               btrim(substring(l.description from 'gi[oờ] m[oở] c[ửu]a:\s*([^·—]+)')) AS hours
          FROM locations l
         WHERE COALESCE(l.opening_hours, '') = ''
           AND l.description ~* 'gi[oờ] m[oở] c[ửu]a:\s*\S'
           AND COALESCE(l.created_by::text, '') = ''
    )
    UPDATE locations loc
       SET opening_hours = left(parsed.hours, 120)
      FROM parsed
     WHERE loc.id = parsed.id AND COALESCE(parsed.hours, '') <> '';
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'locations: recovered % opening hours', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'recover locations opening_hours: %', SQLERRM;
END $$;

-- 1Q. Dọn mô tả POI bị nhồi tag OSM thô + dòng nguồn ---------------------------
-- Popup bản đồ chỉ rộng 260px. Dữ liệu crawl cũ có mô tả kiểu
-- "Quán/cafe có wifi — internet: wifi không dây · có chỗ ngồi ngoài trời · giờ
-- mở cửa: … · món: coffee_shop, regional, bubble_tea Nguồn chính thức: … ·
-- Kiểm chứng: …": chiếm 5 dòng, đẩy "Tiện ích xung quanh" ra khỏi khung.
-- Nguồn đã nằm ở `source_url` (popup có link riêng), và "internet: wifi" trùng
-- với "có wifi" ngay đầu câu.
-- Chỉ sửa mô tả **crawler tạo** (có marker nguồn); mô tả người dùng/seed curated
-- không có marker nên không bị đụng. Idempotent: chạy lại không thay gì.

DO $$
DECLARE n int;
BEGIN
    WITH cleaned AS (
        SELECT p.id,
               NULLIF(
                   array_to_string(
                       (array_agg(btrim(t.part) ORDER BY t.ord)
                          FILTER (WHERE btrim(t.part) <> ''
                                    AND btrim(t.part) !~* '^m[oó]n:.*_'
                                    AND btrim(t.part) !~* '^gi[oờ] m[oở] c[ửu]a'
                                    AND btrim(t.part) !~* '^m[oở] c[ửu]a'
                                    AND NOT (btrim(t.part) ~* '^internet:'
                                             AND btrim(t.part) ~* 'wifi')) )[1:3],
                       ' · '
                   ), ''
               ) AS desc_clean
          FROM map_points p
          CROSS JOIN LATERAL regexp_split_to_table(
                   regexp_replace(
                       regexp_replace(COALESCE(p.description, ''),
                                      '\s*Nguồn chính thức:.*$', '', 'g'),
                       '[—]', '·', 'g'
                   ), '·'
               ) WITH ORDINALITY AS t(part, ord)
         WHERE p.description ~ 'Nguồn chính thức:'
           AND COALESCE(p.created_by::text, '') = ''
         GROUP BY p.id
    )
    UPDATE map_points mp
       SET description = cleaned.desc_clean
      FROM cleaned
     WHERE mp.id = cleaned.id
       AND mp.description IS DISTINCT FROM cleaned.desc_clean;
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'map_points: cleaned % crawled descriptions', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'clean map_points description: %', SQLERRM;
END $$;

DO $$
DECLARE n int;
BEGIN
    WITH cleaned AS (
        SELECT l.id,
               NULLIF(
                   array_to_string(
                       (array_agg(btrim(t.part) ORDER BY t.ord)
                          FILTER (WHERE btrim(t.part) <> ''
                                    AND btrim(t.part) !~* '^m[oó]n:.*_'
                                    AND btrim(t.part) !~* '^gi[oờ] m[oở] c[ửu]a'
                                    AND btrim(t.part) !~* '^m[oở] c[ửu]a'
                                    AND NOT (btrim(t.part) ~* '^internet:'
                                             AND btrim(t.part) ~* 'wifi')) )[1:3],
                       ' · '
                   ), ''
               ) AS desc_clean
          FROM locations l
          CROSS JOIN LATERAL regexp_split_to_table(
                   regexp_replace(
                       regexp_replace(COALESCE(l.description, ''),
                                      '\s*Nguồn chính thức:.*$', '', 'g'),
                       '[—]', '·', 'g'
                   ), '·'
               ) WITH ORDINALITY AS t(part, ord)
         WHERE l.description ~ 'Nguồn chính thức:'
           AND COALESCE(l.created_by::text, '') = ''
         GROUP BY l.id
    )
    UPDATE locations loc
       SET description = cleaned.desc_clean
      FROM cleaned
     WHERE loc.id = cleaned.id
       AND loc.description IS DISTINCT FROM cleaned.desc_clean;
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'locations: cleaned % crawled descriptions', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'clean locations description: %', SQLERRM;
END $$;

-- 1R. Cờ "đã xác minh" chỉ được bật khi có bằng chứng -------------------------
-- Curated seed từng ghi verified=true cho 46 POI mà không có verification record
-- nào. `verify_pois.py` chỉ đụng dòng crawler (created_by IS NULL), nên các dòng
-- có created_by sẽ giữ cờ giả mãi mãi. Bước này hạ mọi cờ không có
-- verification.status='confirmed' về false, để badge có nghĩa: chỉ hiện trên POI
-- đã được đối chiếu OSM + Wikidata thật.
DO $$
DECLARE n int;
BEGIN
    UPDATE map_points
       SET verified = false
     WHERE verified IS TRUE
       AND COALESCE(jsonb_extract_path_text(to_jsonb(map_points), 'verification', 'status'), '') <> 'confirmed';
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'map_points: cleared % unverified badges', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'clear rebadged (map_points): %', SQLERRM;
END $$;

DO $$
DECLARE n int;
BEGIN
    UPDATE locations
       SET is_verified = false
     WHERE is_verified IS TRUE
       AND COALESCE(jsonb_extract_path_text(to_jsonb(locations), 'verification', 'status'), '') <> 'confirmed';
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'locations: cleared % unverified badges', n;
EXCEPTION WHEN others THEN
    RAISE WARNING 'clear rebadged (locations): %', SQLERRM;
END $$;
"""



def ins(table, cols, select, key):
    return (
        f"INSERT INTO {table} ({', '.join(cols)})\n"
        f"SELECT {select}\n"
        f"WHERE NOT EXISTS (SELECT 1 FROM {table} WHERE {key});"
    )


def build_seeds():
    out = []

    out.append("\n-- Học bổng (11 tổ chức thật, có nguồn)")
    for (key, title, desc, provider, location, value, deadline, eligibility, url) in D.SCHOLARSHIPS:
        out.append(ins(
            "scholarships",
            ["title", "description", "provider", "location", "value_amount", "deadline",
             "eligibility_criteria", "apply_url", "status"],
            ", ".join([
                q(title), q(D.with_source(desc, url)), q(provider), "NULL",
                str(value) if value else "0",
                q(str(deadline)[:10]) + "::timestamp" if deadline else "NULL",
                j([c.strip() for c in eligibility.split(",")]),
                q(url), "'active'",
            ]),
            f"title = {q(title)}",
        ))

    out.append("\n-- Chương trình quốc tế")
    for (key, title, typ, desc, country, org, deadline, benefits, url) in D.INTERNATIONAL_PROGRAMS:
        out.append(ins(
            "international_programs",
            ["title", "type", "description", "host_country", "organization",
             "application_deadline", "benefits", "apply_url"],
            ", ".join([
                q(title), q(typ), q(D.with_source(desc, url)), q(country), q(org),
                q(str(deadline)[:10]) + "::timestamptz" if deadline else "NULL",
                j(benefits) if benefits else "NULL",
                q(url),
            ]),
            f"title = {q(title)}",
        ))

    out.append("\n-- Cơ hội (cuộc thi / sự kiện)")
    for (key, title, typ, desc, org, address, deadline, req, benefits, url, tags, region) in D.OPPORTUNITIES:
        out.append(ins(
            "opportunities",
            ["title", "type", "description", "organization", "address", "deadline",
             "requirements", "benefits", "url", "field_tags", "region", "status"],
            ", ".join([
                q(title), q(typ), q(D.with_source(desc, url)), q(org), q(address),
                q(str(deadline)[:10]) + "::timestamptz" if deadline else "NULL",
                q(req), q(benefits), q(url), j(tags), q(region), "'active'",
            ]),
            f"title = {q(title)}",
        ))

    out.append("\n-- Thực tập")
    for (key, title, company, field, address, salary, duration, req, benefits, url) in D.INTERNSHIPS:
        desc = D.with_source(
            f"Chương trình thực tập tại {company}. Xem vị trí đang mở và nộp hồ sơ trên "
            f"trang tuyển dụng chính thức.",
            url,
        )
        out.append(ins(
            "internships",
            ["title", "description", "field", "salary_range", "duration",
             "requirements", "benefits", "status"],
            ", ".join([
                q(title), q(desc), q(field), q(salary), q(duration),
                q(req), q(benefits), "'open'",
            ]),
            f"title = {q(title)}",
        ))

    out.append("\n-- Sự kiện (end_date > start_date theo chk_events_dates)")
    for (key, title, desc, typ, address, start, end, url, tags, is_online) in D.EVENTS:
        out.append(ins(
            "events",
            ["title", "description", "type", "address", "start_date", "end_date",
             "status", "tags", "is_online", "source_url"],
            ", ".join([
                q(title), q(D.with_source(desc, url)), q(typ), q(address),
                q(start) + "::timestamptz", q(end) + "::timestamptz",
                "'upcoming'", j(tags) if tags else "NULL",
                "true" if is_online else "false", q(url),
            ]),
            f"title = {q(title)}",
        ))

    out.append("\n-- Hackathon")
    for (key, title, desc, start, end, status, url) in D.HACKATHONS:
        out.append(ins(
            "hackathons",
            ["title", "description", "start_date", "end_date", "status"],
            ", ".join([
                q(title), q(D.with_source(desc, url)),
                q(str(start)) + "::timestamptz", q(str(end)) + "::timestamptz", q(status),
            ]),
            f"title = {q(title)}",
        ))

    out.append("\n-- Lộ trình nghề nghiệp")
    for (key, title, field, desc, skills, roadmap, salary, demand, resources) in D.CAREER_PATHS:
        out.append(ins(
            "career_paths",
            ["title", "field", "description", "skills_required", "roadmap_json",
             "salary_range", "demand_level", "resources"],
            ", ".join([
                q(title), q(field), q(desc), j(skills), j(roadmap),
                q(salary), q(demand), j(resources),
            ]),
            f"title = {q(title)}",
        ))

    coords = {
        "lab-ltv": (10.9482, 106.8624),
        "lab-lhu-robotics": (10.9631, 106.8085),
        "lab-nguyen-trai": (10.9501, 106.8351),
        "lab-tran-bien": (10.9581, 106.8448),
        "lab-long-khanh": (10.9280, 107.2450),
        "lab-dnu": (10.9423, 106.8475),
    }
    out.append("\n-- Phòng lab STEM (equipment là text[] trên production)")
    for (key, name, address, desc, equipment, contact) in D.STEM_LABS:
        lat, lng = coords[key]
        out.append(ins(
            "stem_labs",
            ["name", "location_point", "description", "equipment", "location_point_text",
             "capacity", "booking_available", "contact"],
            ", ".join([
                q(name), point(lat, lng), q(desc), text_array(equipment),
                q(address), "20", "true",
                q(D.with_source(f"Liên hệ: {contact}", contact)),
            ]),
            f"name = {q(name)}",
        ))
    out.append(
        "-- 6 lab cũ bị seed với booking_available=false nên StemTool trả 0 dòng.\n"
        "UPDATE stem_labs\n"
        "   SET booking_available = true,\n"
        "       capacity = GREATEST(COALESCE(capacity, 0), 20)\n"
        " WHERE name IN (" + ", ".join(q(x[1]) for x in D.STEM_LABS) + ");"
    )

    out.append("\n-- Thách thức xanh (chiến dịch thật có nguồn)")
    for (key, title, desc, typ, start, end, points, url, address, lat, lng) in D.GREEN_CHALLENGES:
        out.append(ins(
            "green_challenges",
            ["title", "description", "type", "start_date", "end_date", "points_reward",
             "participant_count", "status", "lat", "lng", "address"],
            ", ".join([
                q(title), q(D.with_source(desc, url)), q(typ),
                q(str(start)) + "::timestamp", q(str(end)) + "::timestamp",
                str(points), "0", "'active'", str(lat), str(lng), q(address),
            ]),
            f"title = {q(title)}",
        ))

    # §43: dòng cũ có thể đã tồn tại với toạ độ ngoài tỉnh (seed trước đây neo
    # Hà Nội/TP.HCM); `WHERE NOT EXISTS` bỏ qua nên phải UPDATE lại toạ độ.
    out.append("\n-- §43 neo lại toạ độ chiến dịch xanh vào đúng vùng Đồng Nai")
    for (key, title, desc, typ, start, end, points, url, address, lat, lng) in D.GREEN_CHALLENGES:
        out.append(
            "UPDATE green_challenges\n"
            f"   SET lat = {lat}, lng = {lng}, address = {q(address)},\n"
            "       start_date = " + (q(str(start)) + "::timestamp" if start else "NULL") + ",\n"
            "       end_date = " + (q(str(end)) + "::timestamp" if end else "NULL") + "\n"
            f" WHERE title = {q(title)};"
        )

    out.append("\n-- §43 neo lại toạ độ chiến dịch xanh vào đúng vùng Đồng Nai")
    for (key, title, desc, typ, start, end, points, url, address, lat, lng) in D.GREEN_CHALLENGES:
        out.append(
            "UPDATE green_challenges\n"
            "   SET lat = %s, lng = %s, address = %s\n"
            " WHERE title = %s;" % (lat, lng, q(address), q(title))
        )

    out.append("\n-- Chiến dịch hè")
    for (key, name, year, location, status, desc, lat, lng) in D.SUMMER_CAMPAIGNS:
        out.append(ins(
            "summer_campaigns",
            ["name", "year", "location", "status", "description", "lat", "lng"],
            ", ".join([
                q(name), str(int(year)), q(location), "'active'",
                q(D.with_source(desc, "https://doanthanhnien.vn/")),
                str(lat), str(lng),
            ]),
            f"name = {q(name)}",
        ))

    out.append("\n-- §43 neo lại toạ độ chiến dịch hè vào đúng vùng Đồng Nai")
    for (key, name, year, location, status, desc, lat, lng) in D.SUMMER_CAMPAIGNS:
        out.append(
            "UPDATE summer_campaigns\n"
            f"   SET lat = {lat}, lng = {lng}, location = {q(location)}\n"
            f" WHERE name = {q(name)};"
        )

    out.append("\n-- §43 neo lại toạ độ chiến dịch hè vào đúng vùng Đồng Nai")
    for (key, name, year, location, status, desc, lat, lng) in D.SUMMER_CAMPAIGNS:
        out.append(
            "UPDATE summer_campaigns\n"
            "   SET lat = %s, lng = %s, location = %s\n"
            " WHERE name = %s;" % (lat, lng, q(location), q(name))
        )

    out.append("\n-- Chiến dịch quyên góp")
    for (key, title, desc, target, org, address, start, end, url, lat, lng) in D.DONATION_CAMPAIGNS:
        out.append(ins(
            "donation_campaigns",
            ["title", "description", "target_amount", "current_amount", "address",
             "location_point", "status", "start_date", "end_date", "source_url"],
            ", ".join([
                q(title), q(D.with_source(desc, url)),
                str(target) if target else "0", "0",
                q(address), point(lat, lng), "'active'",
                q(str(start)[:19]) + "::timestamp" if start else "NULL",
                q(str(end)[:19]) + "::timestamp" if end else "NULL",
                q(url),
            ]),
            f"title = {q(title)}",
        ))

    out.append("\n-- §43 neo lại toạ độ chiến dịch quyên góp vào đúng vùng Đồng Nai")
    for (key, title, desc, target, org, address, start, end, url, lat, lng) in D.DONATION_CAMPAIGNS:
        if lat is None or lng is None:
            continue
        out.append(
            "UPDATE donation_campaigns\n"
            f"   SET location_point = ST_SetSRID(ST_MakePoint({lng}, {lat}), 4326)::geography,\n"
            f"       address = {q(address)}\n"
            f" WHERE title = {q(title)}\n"
            "   AND (location_point IS NULL\n"
            f"        OR ST_Y(location_point::geometry) < 10.32\n"
            f"        OR ST_Y(location_point::geometry) > 11.56\n"
            f"        OR ST_X(location_point::geometry) < 106.36\n"
            f"        OR ST_X(location_point::geometry) > 107.56);"
        )

    out.append("\n-- §43 neo lại toạ độ chiến dịch quyên góp vào đúng vùng Đồng Nai")
    for (key, title, desc, target, org, address, start, end, url, lat, lng) in D.DONATION_CAMPAIGNS:
        if lat is None or lng is None:
            continue
        out.append(
            "UPDATE donation_campaigns\n"
            "   SET location_point = ST_SetSRID(ST_MakePoint(%s, %s), 4326)::geography,\n"
            "       address = %s,\n"
            "       target_amount = %s\n"
            " WHERE title = %s\n"
            "   AND (location_point IS NULL OR ST_Y(location_point::geometry) < 10.32\n"
            "        OR ST_Y(location_point::geometry) > 11.56\n"
            "        OR ST_X(location_point::geometry) < 106.36\n"
            "        OR ST_X(location_point::geometry) > 107.56\n"
            "        OR target_amount IS NULL OR target_amount = 0);"
            % (lng, lat, q(address), target or 0, q(title))
        )

    out.append("\n-- Học liệu (nguồn mở thật; tags là text[] trên production)")
    for (key, title, desc, typ, subject, grade, tags, url) in D.LEARNING_MATERIALS:
        out.append(ins(
            "learning_materials",
            ["title", "description", "type", "subject", "grade", "tags",
             "file_url", "status"],
            ", ".join([
                q(title), q(D.with_source(desc, url)), q(typ), q(subject), q(grade),
                text_array(tags), q(url), "'published'",
            ]),
            f"title = {q(title)}",
        ))

    out.append("\n-- Nhóm cộng đồng")
    for (key, name, desc, typ, url) in D.GROUPS:
        out.append(ins(
            "groups",
            ["name", "description", "type", "member_count", "privacy"],
            ", ".join([q(name), q(D.with_source(desc, url)), q(typ), "0", "'public'"]),
            f"name = {q(name)}",
        ))

    out.append("\n-- Không gian học tập (amenities là jsonb trên production)")
    for (key, name, typ, lat, lng, address, desc, has_wifi, has_power, quietness,
         opening_hours, amenities, rating_avg, total_capacity, url) in D.LEARNING_SPOTS:
        out.append(ins(
            "learning_spots",
            ["name", "location", "type", "address", "description", "has_wifi",
             "has_power_outlets", "quietness", "opening_hours", "amenities",
             "rating_avg", "total_capacity"],
            ", ".join([
                q(name), point(lat, lng), q(typ), q(address),
                q(D.with_source(desc, url)),
                "true" if has_wifi else "false",
                "true" if has_power else "false",
                str(quietness) if quietness is not None else "NULL",
                q(opening_hours) if opening_hours else "NULL",
                j(amenities) if amenities else "NULL",
                str(rating_avg) if rating_avg is not None else "0",
                str(total_capacity) if total_capacity is not None else "50",
            ]),
            f"name = {q(name)}",
        ))

    out.append("\n-- Vùng ngập lụt (geometry Polygon)")
    for (key, name, desc, rings, risk, meta, url) in D.FLOOD_ZONES:
        out.append(ins(
            "flood_zones",
            ["name", "description", "coordinates", "risk_level", "metadata"],
            ", ".join([
                q(name), q(D.with_source(desc, url)), polygon(rings),
                q(risk), j(meta) if meta else "NULL",
            ]),
            f"name = {q(name)}",
        ))

    out.append("\n-- Module / Feature (bảng hệ thống)")
    for (key, name, desc) in D.MODULES:
        out.append(ins("modules", ["id", "name", "description"],
                       ", ".join([q(key), q(name), q(desc)]), f"id = {q(key)}"))
    for (key, name, mod_key, desc) in D.FEATURES:
        out.append(ins("features", ["id", "name", "module_id", "description"],
                       ", ".join([q(key), q(name), q(mod_key), q(desc)]), f"id = {q(key)}"))

    out.append("\n-- Bài viết cộng đồng (author + nhóm thật; media_urls là text)")
    for (key, author_id, group_key, title, content, media_urls, tags,
         like_count, comment_count, status, pinned, created_at) in D.POSTS:
        group_name = next((g[1] for g in D.GROUPS if g[0] == group_key), None)
        group_expr = (f"(SELECT id FROM groups WHERE name = {q(group_name)})"
                      if group_name else "NULL")
        media = json.loads(media_urls) if isinstance(media_urls, str) else (media_urls or [])
        media_url = media[0] if media else None
        out.append(
            "INSERT INTO posts (author_id, group_id, title, content, media_urls, tags,\n"
            "                    like_count, comment_count, status, pinned, created_at, source)\n"
            f"SELECT {q(author_id)}::uuid, {group_expr}, {q(title)}, {q(content)},\n"
            f"       {q(media_url)}, {j(tags)}, {int(like_count)}, {int(comment_count)},\n"
            f"       'active', {'true' if pinned else 'false'}, "
            f"{q(str(created_at)[:19])}::timestamp, 'community'\n"
            f"WHERE NOT EXISTS (SELECT 1 FROM posts WHERE title = {q(title)})\n"
            f"  AND EXISTS (SELECT 1 FROM users WHERE id = {q(author_id)}::uuid);"
        )

    out.append("\n-- Mentor (user thật; `location` chỉ update nếu cột tồn tại)")
    for (key, user_id, bio, specialties, exp, rating, sessions, hourly, location) in D.MENTORS:
        out.append(
            "INSERT INTO mentors (user_id, bio, specialties, experience_years, rating_avg,\n"
            "                     total_sessions, hourly_rate, is_verified)\n"
            f"SELECT {q(user_id)}::uuid, {q(bio)}, {j(specialties)}, {int(exp)}, {rating},\n"
            f"       {int(sessions)}, {hourly if hourly is not None else 'NULL'}, true\n"
            f"WHERE NOT EXISTS (SELECT 1 FROM mentors WHERE user_id = {q(user_id)}::uuid)\n"
            f"  AND EXISTS (SELECT 1 FROM users WHERE id = {q(user_id)}::uuid);"
        )
    out.append(
        "DO $$\nBEGIN\n"
        "    IF EXISTS (SELECT 1 FROM information_schema.columns\n"
        "               WHERE table_schema='public' AND table_name='mentors'\n"
        "                 AND column_name='location') THEN\n"
        + "\n".join(
            f"        UPDATE mentors SET location = {q(location)} WHERE user_id = {q(user_id)}::uuid;"
            for (key, user_id, bio, specialties, exp, rating, sessions, hourly, location) in D.MENTORS
            if location
        )
        + "\n    END IF;\nEND $$;"
    )

    out.append("\n-- Lịch rảnh mentor")
    for (key, mentor_user_id, day, start, end) in D.MENTOR_AVAILABILITIES:
        out.append(
            "INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)\n"
            f"SELECT {q(mentor_user_id)}::uuid, {int(day)}, {q(start)}::time, {q(end)}::time, true\n"
            "WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities\n"
            f"                   WHERE mentor_id = {q(mentor_user_id)}::uuid\n"
            f"                     AND day_of_week = {int(day)}\n"
            f"                     AND start_time = {q(start)}::time)\n"
            f"  AND EXISTS (SELECT 1 FROM users WHERE id = {q(mentor_user_id)}::uuid);"
        )

    out.append("\n-- Bình luận (gắn theo tiêu đề bài viết)")
    for (post_key, author_id, content) in D.COMMENTS:
        post_title = next((p[3] for p in D.POSTS if p[0] == post_key), None)
        if not post_title:
            continue
        out.append(
            "INSERT INTO comments (post_id, author_id, content)\n"
            f"SELECT p.id, {q(author_id)}::uuid, {q(content)}\n"
            "FROM posts p\n"
            f"WHERE p.title = {q(post_title)}\n"
            "  AND NOT EXISTS (SELECT 1 FROM comments c\n"
            f"                   WHERE c.post_id = p.id AND c.author_id = {q(author_id)}::uuid\n"
            f"                     AND c.content = {q(content)});"
        )
    return "\n".join(out)


HEADER = f"""-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- ============================================================================
-- EduMap — SỬA SCHEMA + SEED DỮ LIỆU THẬT cho production (Supabase)
-- Sinh tự động {TODAY} bởi scripts/export_production_sql.py
--
-- Nguồn dữ liệu: scripts/real_vn_data.py — tổ chức Việt Nam thật, mỗi dòng
-- kết thúc bằng "Nguồn chính thức: <url> · Kiểm chứng: <ngày>".
-- Không có dữ liệu random hay do LLM bịa ra (§26 data policy).
--
-- CÁCH DÙNG
--   1. Supabase → SQL Editor → New query
--   2. Dán toàn bộ file này → Run
--
-- Chạy lại an toàn: mọi INSERT đều `WHERE NOT EXISTS`.
-- Nên backup trước (Supabase → Database → Backups).
--
-- File này KHÔNG xoá dữ liệu thật; chỉ xoá bản ghi trùng và 3 thử thách xanh
-- bịa (không có "Nguồn chính thức").
--
-- Không bọc BEGIN/COMMIT: mỗi bước sửa schema tự bắt lỗi (DO ... EXCEPTION),
-- nên không có chuyện một câu lỗi rollback cả file.
-- ============================================================================

"""

FOOTER = """

-- ---------------------------------------------------------------------------
-- KIỂM TRA nhanh sau khi chạy
-- ---------------------------------------------------------------------------
-- SELECT 'scholarships', count(*) FROM scholarships
-- UNION ALL SELECT 'learning_materials', count(*) FROM learning_materials
-- UNION ALL SELECT 'green_challenges', count(*) FROM green_challenges
-- UNION ALL SELECT 'stem_labs (booking)', count(*) FROM stem_labs WHERE booking_available
-- UNION ALL SELECT 'flood_zones', count(*) FROM flood_zones
-- UNION ALL SELECT 'mentor_availabilities', count(*) FROM mentor_availabilities
-- UNION ALL SELECT 'posts (curated)', count(*) FROM posts WHERE source = 'community';

"""


def main():
    # Cuộc thi curated cũng mang marker `Nguồn chính thức:` nên phải nằm trong
    # danh sách miễn trừ của bước dọn 1O, nếu không cleanup hằng đêm xoá mất.
    curated = ", ".join(q(h[1].lower()) for h in D.HACKATHONS) or "''"
    cleanup_body = CLEANUP.replace("__CURATED_HACKATHON_TITLES__", curated)

    body = HEADER + SCHEMA + "\n" + cleanup_body + "\n" + build_seeds() + "\n" + FOOTER
    open(OUT, "w", encoding="utf-8").write(body)
    print(f"Đã ghi {OUT} ({len(body.splitlines())} dòng, {len(body)/1024:.0f} KB)")

    # File dọn rác chạy hằng đêm (crawl-nightly.yml). Sinh từ cùng nguồn nên
    # không bao giờ lệch với seed_production.sql.
    cleanup = (
        "-- SPDX-License-Identifier: Apache-2.0\n"
        "-- Copyright 2026 NgocTanCSE and contributors\n"
        "--\n"
        "-- Licensed under the Apache License, Version 2.0; see LICENSE.\n"
        "\n"
        "-- ============================================================================\n"
        "-- EduMap — DỌN DỮ LIỆU RÁC trên production (chạy hằng đêm)\n"
        f"-- Sinh tự động {TODAY} bởi scripts/export_production_sql.py\n"
        "-- Chạy: psql \"$SUPABASE_URL\" -f backend/src/database/migrations/cleanup_production.sql\n"
        "-- Idempotent, không xoá dữ liệu người dùng tạo (created_by IS NOT NULL).\n"
        "-- ============================================================================\n\n"
        + cleanup_body
    )
    open(OUT_CLEANUP, "w", encoding="utf-8").write(cleanup)
    print(
        f"Đã ghi {OUT_CLEANUP} ({len(cleanup.splitlines())} dòng, "
        f"{len(cleanup)/1024:.0f} KB)"
    )


if __name__ == "__main__":
    main()
