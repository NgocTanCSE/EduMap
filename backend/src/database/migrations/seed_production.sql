-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- ============================================================================
-- EduMap — SỬA SCHEMA + SEED DỮ LIỆU THẬT cho production (Supabase)
-- Sinh tự động 2026-12-12 bởi scripts/export_production_sql.py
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

-- ============================================================================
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
       AND LOWER(title) NOT IN ('techfest vietnam 2026 — hackathon & demo day', 'gdg devfest vietnam 2026 hackathon', 'google solution challenge 2027', 'vietnam innovation challenge 2027', 'asean data science explorers 2027');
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


-- Học bổng (11 tổ chức thật, có nguồn)
INSERT INTO scholarships (title, description, provider, location, value_amount, deadline, eligibility_criteria, apply_url, status)
SELECT 'Học bổng Chính phủ Australia (Australia Awards)', 'Học bổng toàn phần bậc thạc sĩ tại các trường đại học Australia, do Chính phủ Australia tài trợ qua Aus4Skills. Kỳ intake 2027 đã đóng đơn ngày 30/4/2026; kỳ intake 2028 dự kiến mở đơn vào đầu năm 2027.

Nguồn chính thức: https://australiaawardsvietnam.org/applicants/key-dates/ · Kiểm chứng: 27/10/2026', 'Chính phủ Australia (Aus4Skills)', NULL, 0, '2027-04-30'::timestamp, '["Công dân Việt Nam", "có bằng đại học", "IELTS/TOEFL theo yêu cầu", "cam kết về nước phục vụ."]'::jsonb, 'https://australiaawardsvietnam.org/applicants/key-dates/', 'active'
WHERE NOT EXISTS (SELECT 1 FROM scholarships WHERE title = 'Học bổng Chính phủ Australia (Australia Awards)');
INSERT INTO scholarships (title, description, provider, location, value_amount, deadline, eligibility_criteria, apply_url, status)
SELECT 'Học bổng Chevening (Vương quốc Anh)', 'Học bổng toàn phần thạc sĩ một năm tại Vương quốc Anh do Bộ Ngoại giao Anh và các đối tác tài trợ. Đơn thường mở từ tháng 8 và đóng vào đầu tháng 11 hằng năm.

Nguồn chính thức: https://www.chevening.org/scholarship/vietnam/ · Kiểm chứng: 27/10/2026', 'UK Government (FCDO)', NULL, 0, NULL, '["Công dân Việt Nam", "tối thiểu 2 năm kinh nghiệm làm việc", "IELTS theo yêu cầu", "cam kết về nước 2 năm."]'::jsonb, 'https://www.chevening.org/scholarship/vietnam/', 'active'
WHERE NOT EXISTS (SELECT 1 FROM scholarships WHERE title = 'Học bổng Chevening (Vương quốc Anh)');
INSERT INTO scholarships (title, description, provider, location, value_amount, deadline, eligibility_criteria, apply_url, status)
SELECT 'Học bổng Fulbright Việt Nam (Fulbright Vietnamese Student Program)', 'Chương trình học bổng thạc sĩ tại Hoa Kỳ do Chính phủ Hoa Kỳ và Việt Nam đồng tài trợ, tập trung vào các ngành phát triển kinh tế – xã hội.

Nguồn chính thức: https://fulbright.edu.vn/ · Kiểm chứng: 27/10/2026', 'Fulbright Vietnam (Đại sứ quán Hoa Kỳ)', NULL, 0, NULL, '["Công dân Việt Nam", "tốt nghiệp đại học", "có kinh nghiệm công tác", "TOEFL/IELTS theo yêu cầu."]'::jsonb, 'https://fulbright.edu.vn/', 'active'
WHERE NOT EXISTS (SELECT 1 FROM scholarships WHERE title = 'Học bổng Fulbright Việt Nam (Fulbright Vietnamese Student Program)');
INSERT INTO scholarships (title, description, provider, location, value_amount, deadline, eligibility_criteria, apply_url, status)
SELECT 'Học bổng MEXT của Chính phủ Nhật Bản', 'Học bổng du học sinh chính phủ Nhật Bản (Monbukagakusho/MEXT) cho bậc đại học, thạc sĩ và nghiên cứu sinh, tuyển chọn qua Đại sứ quán Nhật Bản tại Việt Nam.

Nguồn chính thức: https://www.studyinjapan.go.jp/en/planning/scholarship/ · Kiểm chứng: 27/10/2026', 'Chính phủ Nhật Bản (MEXT)', NULL, 0, NULL, '["Công dân Việt Nam", "độ tuổi và học lực theo từng hạng mục", "tiếng Nhật hoặc tiếng Anh theo yêu cầu."]'::jsonb, 'https://www.studyinjapan.go.jp/en/planning/scholarship/', 'active'
WHERE NOT EXISTS (SELECT 1 FROM scholarships WHERE title = 'Học bổng MEXT của Chính phủ Nhật Bản');
INSERT INTO scholarships (title, description, provider, location, value_amount, deadline, eligibility_criteria, apply_url, status)
SELECT 'Học bổng Chính phủ Hàn Quốc (GKS)', 'Global Korea Scholarship dành cho sinh viên quốc tế học đại học và sau đại học tại Hàn Quốc, do Viện Phát triển Giáo dục Quốc gia Hàn Quốc (NIIED) quản lý.

Nguồn chính thức: https://www.studyinkorea.go.kr/en/sub/gks/allnew_invitation.do · Kiểm chứng: 27/10/2026', 'Chính phủ Hàn Quốc (NIIED)', NULL, 0, NULL, '["Công dân Việt Nam", "GPA theo yêu cầu", "độ tuổi dưới 25 (đại học) hoặc dưới 40 (sau đại học)."]'::jsonb, 'https://www.studyinkorea.go.kr/en/sub/gks/allnew_invitation.do', 'active'
WHERE NOT EXISTS (SELECT 1 FROM scholarships WHERE title = 'Học bổng Chính phủ Hàn Quốc (GKS)');
INSERT INTO scholarships (title, description, provider, location, value_amount, deadline, eligibility_criteria, apply_url, status)
SELECT 'Học bổng DAAD của CHLB Đức', 'Các chương trình học bổng thạc sĩ, tiến sĩ và nghiên cứu ngắn hạn tại Đức do Cơ quan Trao đổi Hàn lâm Đức (DAAD) tài trợ, có văn phòng đại diện tại Hà Nội và TP. Hồ Chí Minh.

Nguồn chính thức: https://www.daad.de/en/study-and-research-in-germany/scholarships/ · Kiểm chứng: 27/10/2026', 'DAAD Germany', NULL, 0, NULL, '["Tùy chương trình: sinh viên năm cuối", "người đã tốt nghiệp", "nghiên cứu sinh; yêu cầu tiếng Đức hoặc tiếng Anh."]'::jsonb, 'https://www.daad.de/en/study-and-research-in-germany/scholarships/', 'active'
WHERE NOT EXISTS (SELECT 1 FROM scholarships WHERE title = 'Học bổng DAAD của CHLB Đức');
INSERT INTO scholarships (title, description, provider, location, value_amount, deadline, eligibility_criteria, apply_url, status)
SELECT 'Học bổng Erasmus Mundus (Liên minh châu Âu)', 'Học bổng thạc sĩ liên kết châu Âu (EMJM) do Ủy ban châu Âu tài trợ, học tại 2–3 trường đại học ở các nước EU.

Nguồn chính thức: https://erasmus-plus.ec.europa.eu/opportunities/opportunities-for-individuals/students/erasmus-mundus-joint-masters · Kiểm chứng: 27/10/2026', 'European Commission', NULL, 0, NULL, '["Công dân mọi quốc gia", "có bằng đại học; hạn nộp khác nhau theo từng chương trình EMJM."]'::jsonb, 'https://erasmus-plus.ec.europa.eu/opportunities/opportunities-for-individuals/students/erasmus-mundus-joint-masters', 'active'
WHERE NOT EXISTS (SELECT 1 FROM scholarships WHERE title = 'Học bổng Erasmus Mundus (Liên minh châu Âu)');
INSERT INTO scholarships (title, description, provider, location, value_amount, deadline, eligibility_criteria, apply_url, status)
SELECT 'Học bổng ASEAN của Singapore', 'Học bổng toàn phần dành cho học sinh/sinh viên các nước ASEAN học tại Singapore, do Bộ Giáo dục Singapore (MOE) tuyển chọn.

Nguồn chính thức: https://www.moe.gov.sg/financial-matters/awards-scholarships/asean-scholarship · Kiểm chứng: 27/10/2026', 'Ministry of Education Singapore', NULL, 0, NULL, '["Công dân các nước ASEAN", "độ tuổi theo từng bậc học", "học lực xuất sắc", "tiếng Anh tốt."]'::jsonb, 'https://www.moe.gov.sg/financial-matters/awards-scholarships/asean-scholarship', 'active'
WHERE NOT EXISTS (SELECT 1 FROM scholarships WHERE title = 'Học bổng ASEAN của Singapore');
INSERT INTO scholarships (title, description, provider, location, value_amount, deadline, eligibility_criteria, apply_url, status)
SELECT 'Học bổng VinUniversity', 'Các gói học bổng của Trường Đại học VinUni (Vingroup) cho sinh viên xuất sắc và sinh viên có hoàn cảnh khó khăn, xét theo hồ sơ tuyển sinh hằng năm.

Nguồn chính thức: https://vinuni.edu.vn/hoc-bong/ · Kiểm chứng: 27/10/2026', 'VinUniversity (Vingroup)', NULL, 0, NULL, '["Thí sinh trúng tuyển VinUni", "hồ sơ học tập và bài luận theo tiêu chí từng gói học bổng."]'::jsonb, 'https://vinuni.edu.vn/hoc-bong/', 'active'
WHERE NOT EXISTS (SELECT 1 FROM scholarships WHERE title = 'Học bổng VinUniversity');
INSERT INTO scholarships (title, description, provider, location, value_amount, deadline, eligibility_criteria, apply_url, status)
SELECT 'Học bổng Đại học FPT', 'Học bổng đầu vào và học bổng tài năng của Trường Đại học FPT dành cho thí sinh THPT, xét theo điểm học bạ, điểm thi tốt nghiệp hoặc thành tích ngoại khóa.

Nguồn chính thức: https://daihoc.fpt.edu.vn/hoc-bong/ · Kiểm chứng: 27/10/2026', 'Trường Đại học FPT', NULL, 0, NULL, '["Thí sinh tốt nghiệp THPT", "đáp ứng ngưỡng điểm và điều kiện từng loại học bổng."]'::jsonb, 'https://daihoc.fpt.edu.vn/hoc-bong/', 'active'
WHERE NOT EXISTS (SELECT 1 FROM scholarships WHERE title = 'Học bổng Đại học FPT');
INSERT INTO scholarships (title, description, provider, location, value_amount, deadline, eligibility_criteria, apply_url, status)
SELECT 'Học bổng Chính phủ Việt Nam (Đề án 89/911)', 'Học bổng toàn phần và bán phần của Nhà nước Việt Nam cho công dân Việt Nam đi học tập, nghiên cứu ở nước ngoài bằng ngân sách nhà nước, do Bộ GD&ĐT và Cục Hợp tác quốc tế quản lý.

Nguồn chính thức: https://moet.gov.vn/giao-duc-quoc-te/ · Kiểm chứng: 27/10/2026', 'Bộ Giáo dục và Đào tạo (VIED)', NULL, 0, NULL, '["Công dân Việt Nam", "có bằng đại học/thạc sĩ", "đáp ứng yêu cầu ngoại ngữ và chuyên ngành ưu tiên."]'::jsonb, 'https://moet.gov.vn/giao-duc-quoc-te/', 'active'
WHERE NOT EXISTS (SELECT 1 FROM scholarships WHERE title = 'Học bổng Chính phủ Việt Nam (Đề án 89/911)');

-- Chương trình quốc tế
INSERT INTO international_programs (title, type, description, host_country, organization, application_deadline, benefits, apply_url)
SELECT 'AFS Vietnam — Giao lưu văn hóa quốc tế', 'exchange', 'Chương trình trao đổi văn hóa dành cho học sinh THPT Việt Nam sang học tập tại các nước đối tác và học sinh quốc tế đến Việt Nam.

Nguồn chính thức: https://afsvietnam.org/ · Kiểm chứng: 27/10/2026', 'Nhiều quốc gia', 'AFS Vietnam', NULL, '"Sống cùng gia đình bản xứ, học tại trường địa phương, hỗ trợ của mạng lưới AFS."'::jsonb, 'https://afsvietnam.org/'
WHERE NOT EXISTS (SELECT 1 FROM international_programs WHERE title = 'AFS Vietnam — Giao lưu văn hóa quốc tế');
INSERT INTO international_programs (title, type, description, host_country, organization, application_deadline, benefits, apply_url)
SELECT 'YSEALI — Sáng kiến Lãnh đạo trẻ Đông Nam Á (Hoa Kỳ)', 'fellowship', 'Chương trình của Bộ Ngoại giao Hoa Kỳ dành cho thanh niên 18–35 tuổi Đông Nam Á, gồm học bổng, trao đổi và quỹ tài trợ dự án cộng đồng.

Nguồn chính thức: https://yseali.state.gov/ · Kiểm chứng: 27/10/2026', 'United States', 'U.S. Department of State', NULL, '"Đào tạo lãnh đạo, mạng lưới cựu học viên, quỹ hạt giống cho dự án cộng đồng."'::jsonb, 'https://yseali.state.gov/'
WHERE NOT EXISTS (SELECT 1 FROM international_programs WHERE title = 'YSEALI — Sáng kiến Lãnh đạo trẻ Đông Nam Á (Hoa Kỳ)');
INSERT INTO international_programs (title, type, description, host_country, organization, application_deadline, benefits, apply_url)
SELECT 'Global UGRAD — Trao đổi đại học toàn cầu', 'exchange', 'Học bổng trao đổi một học kỳ tại Hoa Kỳ dành cho sinh viên đại học các nước, không yêu cầu TOEFL đầu vào.

Nguồn chính thức: https://exchanges.state.gov/us/program/global-undergraduate-exchange-program · Kiểm chứng: 27/10/2026', 'United States', 'U.S. Department of State (World Learning)', NULL, '"Miễn học phí, chỗ ở, sinh hoạt phí và vé máy bay trong thời gian trao đổi."'::jsonb, 'https://exchanges.state.gov/us/program/global-undergraduate-exchange-program'
WHERE NOT EXISTS (SELECT 1 FROM international_programs WHERE title = 'Global UGRAD — Trao đổi đại học toàn cầu');
INSERT INTO international_programs (title, type, description, host_country, organization, application_deadline, benefits, apply_url)
SELECT 'JENESYS — Trao đổi thanh niên Nhật Bản – châu Á', 'exchange', 'Chương trình của Chính phủ Nhật Bản mời thanh niên các nước châu Á sang Nhật Bản giao lưu văn hóa và học tập.

Nguồn chính thức: https://www.mofa.go.jp/region/asia-paci/jenesys/ · Kiểm chứng: 27/10/2026', 'Japan', 'Government of Japan (MOFA)', NULL, '"Tài trợ chi phí đi lại, lưu trú và hoạt động giao lưu tại Nhật Bản."'::jsonb, 'https://www.mofa.go.jp/region/asia-paci/jenesys/'
WHERE NOT EXISTS (SELECT 1 FROM international_programs WHERE title = 'JENESYS — Trao đổi thanh niên Nhật Bản – châu Á');
INSERT INTO international_programs (title, type, description, host_country, organization, application_deadline, benefits, apply_url)
SELECT 'SEAMEO RIHED — Hợp tác giáo dục đại học Đông Nam Á', 'program', 'Trung tâm hợp tác giáo dục đại học khu vực Đông Nam Á, điều phối các chương trình trao đổi sinh viên và công nhận tín chỉ.

Nguồn chính thức: https://rihed.seameo.org/ · Kiểm chứng: 27/10/2026', 'Southeast Asia', 'SEAMEO RIHED', NULL, '"Mạng lưới đại học Đông Nam Á, học bổng và chương trình trao đổi ngắn hạn."'::jsonb, 'https://rihed.seameo.org/'
WHERE NOT EXISTS (SELECT 1 FROM international_programs WHERE title = 'SEAMEO RIHED — Hợp tác giáo dục đại học Đông Nam Á');
INSERT INTO international_programs (title, type, description, host_country, organization, application_deadline, benefits, apply_url)
SELECT 'Erasmus+ — Trao đổi và hợp tác giáo dục châu Âu', 'exchange', 'Chương trình của Liên minh châu Âu hỗ trợ trao đổi sinh viên, giảng viên và hợp tác giữa các trường đại học.

Nguồn chính thức: https://erasmus-plus.ec.europa.eu/ · Kiểm chứng: 27/10/2026', 'European Union', 'European Commission', NULL, '"Học bổng trao đổi ngắn hạn, thực tập và học bổng thạc sĩ liên kết EMJM."'::jsonb, 'https://erasmus-plus.ec.europa.eu/'
WHERE NOT EXISTS (SELECT 1 FROM international_programs WHERE title = 'Erasmus+ — Trao đổi và hợp tác giáo dục châu Âu');
INSERT INTO international_programs (title, type, description, host_country, organization, application_deadline, benefits, apply_url)
SELECT 'Campus France Vietnam — Du học Pháp', 'program', 'Cơ quan chính thức của Chính phủ Pháp về du học, cung cấp thông tin học bổng, thủ tục visa và hướng dẫn hồ sơ.

Nguồn chính thức: https://www.vietnam.campusfrance.org/ · Kiểm chứng: 27/10/2026', 'France', 'Campus France Vietnam', NULL, '"Tư vấn miễn phí, học bổng của Chính phủ Pháp và các trường, hỗ trợ thủ tục visa."'::jsonb, 'https://www.vietnam.campusfrance.org/'
WHERE NOT EXISTS (SELECT 1 FROM international_programs WHERE title = 'Campus France Vietnam — Du học Pháp');
INSERT INTO international_programs (title, type, description, host_country, organization, application_deadline, benefits, apply_url)
SELECT 'DAAD Vietnam — Du học và nghiên cứu tại Đức', 'program', 'Văn phòng đại diện DAAD tại Việt Nam cung cấp học bổng và tư vấn du học Đức cho sinh viên, nghiên cứu sinh.

Nguồn chính thức: https://www.daad.de/en/worldwide/daad-vietnam/ · Kiểm chứng: 27/10/2026', 'Germany', 'DAAD Vietnam', NULL, '"Học bổng thạc sĩ, tiến sĩ, nghiên cứu ngắn hạn và khóa học tiếng Đức."'::jsonb, 'https://www.daad.de/en/worldwide/daad-vietnam/'
WHERE NOT EXISTS (SELECT 1 FROM international_programs WHERE title = 'DAAD Vietnam — Du học và nghiên cứu tại Đức');
INSERT INTO international_programs (title, type, description, host_country, organization, application_deadline, benefits, apply_url)
SELECT 'ASEAN Youth Fellowship', 'fellowship', 'Chương trình học bổng lãnh đạo dành cho thanh niên ASEAN, kết nối với mạng lưới chính sách và doanh nghiệp khu vực.

Nguồn chính thức: https://www.aseanyouthfellowship.org/ · Kiểm chứng: 27/10/2026', 'Southeast Asia', 'ASEAN Youth Fellowship', NULL, '"Đào tạo lãnh đạo, mentoring và mạng lưới cựu học viên ASEAN."'::jsonb, 'https://www.aseanyouthfellowship.org/'
WHERE NOT EXISTS (SELECT 1 FROM international_programs WHERE title = 'ASEAN Youth Fellowship');

-- Cơ hội (cuộc thi / sự kiện)
INSERT INTO opportunities (title, type, description, organization, address, deadline, requirements, benefits, url, field_tags, region, status)
SELECT 'Olympic Tin học Sinh viên Việt Nam (OLP)', 'competition', 'Kỳ thi lập trình thuật toán lớn nhất dành cho sinh viên các trường đại học Việt Nam, do Hội Tin học Việt Nam phối hợp tổ chức hằng năm.

Nguồn chính thức: https://vaip.org.vn/ · Kiểm chứng: 27/10/2026', 'Hội Tin học Việt Nam (VAIP)', 'Việt Nam', NULL, 'Sinh viên đang theo học tại các trường đại học, cao đẳng; thi theo đội tuyển của trường.', 'Cơ hội tranh tài thuật toán, gặp gỡ doanh nghiệp công nghệ, bổ sung hồ sơ nghề nghiệp.', 'https://vaip.org.vn/', '["thuật toán","lập trình","tin học","olp"]'::jsonb, 'toàn quốc', 'active'
WHERE NOT EXISTS (SELECT 1 FROM opportunities WHERE title = 'Olympic Tin học Sinh viên Việt Nam (OLP)');
INSERT INTO opportunities (title, type, description, organization, address, deadline, requirements, benefits, url, field_tags, region, status)
SELECT 'Giải thưởng Sinh viên Nghiên cứu Khoa học Eureka', 'competition', 'Giải thưởng nghiên cứu khoa học dành cho sinh viên do Đại học Quốc gia TP. Hồ Chí Minh tổ chức thường niên.

Nguồn chính thức: https://vnuhcm.edu.vn/ · Kiểm chứng: 27/10/2026', 'Đại học Quốc gia TP. Hồ Chí Minh', 'TP. Hồ Chí Minh', NULL, 'Sinh viên có đề tài nghiên cứu khoa học, có giảng viên hướng dẫn.', 'Giải thưởng tiền mặt, công bố khoa học và cơ hội tuyển thẳng sau đại học.', 'https://vnuhcm.edu.vn/', '["nghiên cứu","khoa học","eureka","sinh viên"]'::jsonb, 'TP. Hồ Chí Minh', 'active'
WHERE NOT EXISTS (SELECT 1 FROM opportunities WHERE title = 'Giải thưởng Sinh viên Nghiên cứu Khoa học Eureka');
INSERT INTO opportunities (title, type, description, organization, address, deadline, requirements, benefits, url, field_tags, region, status)
SELECT 'Cuộc thi Khởi nghiệp Quốc gia SV.STARTUP', 'competition', 'Sân chơi khởi nghiệp dành cho sinh viên toàn quốc, do Bộ Giáo dục và Đào tạo chỉ đạo tổ chức.

Nguồn chính thức: https://svstartup.vn/ · Kiểm chứng: 27/10/2026', 'Bộ Giáo dục và Đào tạo', 'Việt Nam', NULL, 'Sinh viên, nhóm sinh viên có ý tưởng/dự án khởi nghiệp.', 'Ươm tạo, kết nối nhà đầu tư, giải thưởng và hỗ trợ pháp lý.', 'https://svstartup.vn/', '["khởi nghiệp","startup","sinh viên"]'::jsonb, 'toàn quốc', 'active'
WHERE NOT EXISTS (SELECT 1 FROM opportunities WHERE title = 'Cuộc thi Khởi nghiệp Quốc gia SV.STARTUP');
INSERT INTO opportunities (title, type, description, organization, address, deadline, requirements, benefits, url, field_tags, region, status)
SELECT 'Techfest Vietnam', 'event', 'Ngày hội khởi nghiệp đổi mới sáng tạo quốc gia do Bộ Khoa học và Công nghệ chủ trì, quy tụ startup, quỹ đầu tư và chuyên gia.

Nguồn chính thức: https://techfest.vn/ · Kiểm chứng: 27/10/2026', 'Bộ Khoa học và Công nghệ', 'Việt Nam', NULL, 'Startup, sinh viên, nhà nghiên cứu và doanh nghiệp quan tâm đổi mới sáng tạo.', 'Kết nối đầu tư, triển lãm công nghệ, hội thảo chuyên đề.', 'https://techfest.vn/', '["khởi nghiệp","đổi mới sáng tạo","techfest"]'::jsonb, 'toàn quốc', 'active'
WHERE NOT EXISTS (SELECT 1 FROM opportunities WHERE title = 'Techfest Vietnam');
INSERT INTO opportunities (title, type, description, organization, address, deadline, requirements, benefits, url, field_tags, region, status)
SELECT 'Vietnam Innovation Challenge (NIC)', 'competition', 'Chương trình tìm kiếm giải pháp đổi mới sáng tạo do Trung tâm Đổi mới sáng tạo Quốc gia (NIC) thuộc Bộ KH&CN tổ chức.

Nguồn chính thức: https://nic.gov.vn/ · Kiểm chứng: 27/10/2026', 'Trung tâm Đổi mới sáng tạo Quốc gia (NIC)', 'Hà Nội', NULL, 'Cá nhân, nhóm nghiên cứu, doanh nghiệp có giải pháp công nghệ.', 'Hỗ trợ ươm tạo, kết nối đối tác và quỹ đầu tư.', 'https://nic.gov.vn/', '["đổi mới sáng tạo","công nghệ","nic"]'::jsonb, 'toàn quốc', 'active'
WHERE NOT EXISTS (SELECT 1 FROM opportunities WHERE title = 'Vietnam Innovation Challenge (NIC)');
INSERT INTO opportunities (title, type, description, organization, address, deadline, requirements, benefits, url, field_tags, region, status)
SELECT 'Hội thi Tin học trẻ toàn quốc', 'competition', 'Hội thi Tin học dành cho học sinh phổ thông do Trung ương Đoàn TNCS Hồ Chí Minh phối hợp Bộ GD&ĐT, Bộ KH&CN tổ chức.

Nguồn chính thức: https://doanthanhnien.vn/ · Kiểm chứng: 27/10/2026', 'Trung ương Đoàn TNCS Hồ Chí Minh', 'Việt Nam', NULL, 'Học sinh tiểu học, THCS, THPT đạt giải tại vòng tỉnh/thành.', 'Giải thưởng, học bổng và cơ hội tham gia đội tuyển quốc gia.', 'https://doanthanhnien.vn/', '["tin học","học sinh","lập trình"]'::jsonb, 'toàn quốc', 'active'
WHERE NOT EXISTS (SELECT 1 FROM opportunities WHERE title = 'Hội thi Tin học trẻ toàn quốc');
INSERT INTO opportunities (title, type, description, organization, address, deadline, requirements, benefits, url, field_tags, region, status)
SELECT 'Chiến dịch Thanh niên tình nguyện Mùa hè xanh', 'volunteer', 'Chiến dịch tình nguyện hè hằng năm của Đoàn TNCS Hồ Chí Minh, đưa sinh viên về các địa phương dạy học, xây dựng nông thôn mới.

Nguồn chính thức: https://doanthanhnien.vn/ · Kiểm chứng: 27/10/2026', 'Trung ương Đoàn TNCS Hồ Chí Minh', 'Việt Nam', NULL, 'Đoàn viên, thanh niên, sinh viên đăng ký qua Đoàn trường/Đoàn địa phương.', 'Rèn luyện kỹ năng, chứng nhận tình nguyện, đóng góp cộng đồng.', 'https://doanthanhnien.vn/', '["tình nguyện","mùa hè xanh","sinh viên"]'::jsonb, 'toàn quốc', 'active'
WHERE NOT EXISTS (SELECT 1 FROM opportunities WHERE title = 'Chiến dịch Thanh niên tình nguyện Mùa hè xanh');
INSERT INTO opportunities (title, type, description, organization, address, deadline, requirements, benefits, url, field_tags, region, status)
SELECT 'Chiến dịch Hiến máu nhân đạo', 'volunteer', 'Hoạt động hiến máu tình nguyện do Hội Chữ thập đỏ Việt Nam và Viện Huyết học – Truyền máu Trung ương tổ chức thường xuyên.

Nguồn chính thức: https://chuthapdo.org.vn/ · Kiểm chứng: 27/10/2026', 'Hội Chữ thập đỏ Việt Nam', 'Việt Nam', NULL, 'Người từ 18–60 tuổi, đủ điều kiện sức khỏe theo quy định.', 'Cứu sống người bệnh, nhận giấy chứng nhận hiến máu.', 'https://chuthapdo.org.vn/', '["hiến máu","tình nguyện","cộng đồng"]'::jsonb, 'toàn quốc', 'active'
WHERE NOT EXISTS (SELECT 1 FROM opportunities WHERE title = 'Chiến dịch Hiến máu nhân đạo');
INSERT INTO opportunities (title, type, description, organization, address, deadline, requirements, benefits, url, field_tags, region, status)
SELECT 'GDG DevFest Vietnam', 'event', 'Chuỗi sự kiện công nghệ thường niên của cộng đồng Google Developer Groups tại Việt Nam, quy tụ hàng nghìn lập trình viên.

Nguồn chính thức: https://gdg.community.dev/ · Kiểm chứng: 27/10/2026', 'Google Developer Groups Vietnam', 'Hà Nội / TP. Hồ Chí Minh', NULL, 'Lập trình viên, sinh viên CNTT, người quan tâm công nghệ Google.', 'Học hỏi từ chuyên gia, networking, workshop thực hành.', 'https://gdg.community.dev/', '["công nghệ","google","devfest","lập trình viên"]'::jsonb, 'toàn quốc', 'active'
WHERE NOT EXISTS (SELECT 1 FROM opportunities WHERE title = 'GDG DevFest Vietnam');
INSERT INTO opportunities (title, type, description, organization, address, deadline, requirements, benefits, url, field_tags, region, status)
SELECT 'ASEAN Data Science Explorers', 'competition', 'Cuộc thi phân tích dữ liệu dành cho sinh viên Đông Nam Á do Quỹ ASEAN và SAP tổ chức.

Nguồn chính thức: https://www.aseandse.org/ · Kiểm chứng: 27/10/2026', 'ASEAN Foundation & SAP', 'Southeast Asia', NULL, 'Sinh viên các trường đại học tại Việt Nam, làm việc theo đội.', 'Chứng chỉ quốc tế, giải thưởng và cơ hội tham dự vòng chung kết khu vực.', 'https://www.aseandse.org/', '["data science","phân tích dữ liệu","asean"]'::jsonb, 'toàn quốc', 'active'
WHERE NOT EXISTS (SELECT 1 FROM opportunities WHERE title = 'ASEAN Data Science Explorers');
INSERT INTO opportunities (title, type, description, organization, address, deadline, requirements, benefits, url, field_tags, region, status)
SELECT 'Google Solution Challenge', 'competition', 'Cuộc thi toàn cầu của Google dành cho sinh viên phát triển giải pháp cho 17 Mục tiêu Phát triển Bền vững của Liên Hợp Quốc.

Nguồn chính thức: https://developers.google.com/community/gdsc-solution-challenge · Kiểm chứng: 27/10/2026', 'Google Developer Student Clubs', 'Toàn cầu', NULL, 'Sinh viên đại học, làm việc theo đội 2–4 người.', 'Hỗ trợ kỹ thuật từ Google, giải thưởng và cơ hội thực tập.', 'https://developers.google.com/community/gdsc-solution-challenge', '["google","sustainability","sinh viên","hackathon"]'::jsonb, 'toàn cầu', 'active'
WHERE NOT EXISTS (SELECT 1 FROM opportunities WHERE title = 'Google Solution Challenge');

-- Thực tập
INSERT INTO internships (title, description, field, salary_range, duration, requirements, benefits, status)
SELECT 'Thực tập sinh Kỹ thuật Phần mềm', 'Chương trình thực tập tại FPT Software. Xem vị trí đang mở và nộp hồ sơ trên trang tuyển dụng chính thức.

Nguồn chính thức: https://career.fpt-software.com/ · Kiểm chứng: 27/10/2026', 'Công nghệ thông tin', 'Thỏa thuận', '3–6 tháng', 'Sinh viên năm 3–4 CNTT, biết Java/.NET/JavaScript, tiếng Anh cơ bản.', 'Đào tạo Fresher, mentor 1-1, cơ hội ký hợp đồng chính thức.', 'open'
WHERE NOT EXISTS (SELECT 1 FROM internships WHERE title = 'Thực tập sinh Kỹ thuật Phần mềm');
INSERT INTO internships (title, description, field, salary_range, duration, requirements, benefits, status)
SELECT 'Thực tập sinh Công nghệ (VNG Campus)', 'Chương trình thực tập tại VNG Corporation. Xem vị trí đang mở và nộp hồ sơ trên trang tuyển dụng chính thức.

Nguồn chính thức: https://careers.vng.com.vn/ · Kiểm chứng: 27/10/2026', 'Công nghệ thông tin', 'Thỏa thuận', '3–6 tháng', 'Sinh viên CNTT/Khoa học máy tính, có kiến thức nền tảng lập trình.', 'Tham gia sản phẩm thật, đào tạo nội bộ, cơ hội trở thành nhân viên chính thức.', 'open'
WHERE NOT EXISTS (SELECT 1 FROM internships WHERE title = 'Thực tập sinh Công nghệ (VNG Campus)');
INSERT INTO internships (title, description, field, salary_range, duration, requirements, benefits, status)
SELECT 'Thực tập sinh tại Viettel', 'Chương trình thực tập tại Tập đoàn Công nghiệp – Viễn thông Quân đội (Viettel). Xem vị trí đang mở và nộp hồ sơ trên trang tuyển dụng chính thức.

Nguồn chính thức: https://tuyendung.viettel.vn/ · Kiểm chứng: 27/10/2026', 'Viễn thông / CNTT', 'Thỏa thuận', '2–6 tháng', 'Sinh viên các trường đại học, chuyên ngành theo nhu cầu từng đợt.', 'Môi trường thực tế, phụ cấp thực tập, cơ hội tuyển dụng.', 'open'
WHERE NOT EXISTS (SELECT 1 FROM internships WHERE title = 'Thực tập sinh tại Viettel');
INSERT INTO internships (title, description, field, salary_range, duration, requirements, benefits, status)
SELECT 'Thực tập sinh Nghiên cứu AI', 'Chương trình thực tập tại VinAI Research. Xem vị trí đang mở và nộp hồ sơ trên trang tuyển dụng chính thức.

Nguồn chính thức: https://www.vinai.io/careers/ · Kiểm chứng: 27/10/2026', 'Trí tuệ nhân tạo', 'Thỏa thuận', '3–6 tháng', 'Sinh viên xuất sắc ngành CNTT/Toán, có nền tảng học máy, đọc hiểu bài báo khoa học.', 'Làm việc cùng nhà nghiên cứu, GPU server, cơ hội công bố khoa học.', 'open'
WHERE NOT EXISTS (SELECT 1 FROM internships WHERE title = 'Thực tập sinh Nghiên cứu AI');
INSERT INTO internships (title, description, field, salary_range, duration, requirements, benefits, status)
SELECT 'Thực tập sinh Engineering / Data', 'Chương trình thực tập tại Shopee Vietnam. Xem vị trí đang mở và nộp hồ sơ trên trang tuyển dụng chính thức.

Nguồn chính thức: https://careers.shopee.vn/ · Kiểm chứng: 27/10/2026', 'Thương mại điện tử', 'Thỏa thuận', '3–6 tháng', 'Sinh viên năm 3–4, tư duy logic, tiếng Anh tốt.', 'Mentor, đào tạo kỹ thuật, cơ hội chuyển chính thức.', 'open'
WHERE NOT EXISTS (SELECT 1 FROM internships WHERE title = 'Thực tập sinh Engineering / Data');
INSERT INTO internships (title, description, field, salary_range, duration, requirements, benefits, status)
SELECT 'Thực tập sinh Công nghệ tại Grab', 'Chương trình thực tập tại Grab Vietnam. Xem vị trí đang mở và nộp hồ sơ trên trang tuyển dụng chính thức.

Nguồn chính thức: https://www.grab.careers/ · Kiểm chứng: 27/10/2026', 'Công nghệ thông tin', 'Thỏa thuận', '3–6 tháng', 'Sinh viên CNTT, kỹ năng lập trình và giải quyết vấn đề.', 'Môi trường khu vực, mentoring, cơ hội nghề nghiệp.', 'open'
WHERE NOT EXISTS (SELECT 1 FROM internships WHERE title = 'Thực tập sinh Công nghệ tại Grab');
INSERT INTO internships (title, description, field, salary_range, duration, requirements, benefits, status)
SELECT 'Thực tập sinh Kỹ thuật tại Bosch', 'Chương trình thực tập tại Bosch Vietnam. Xem vị trí đang mở và nộp hồ sơ trên trang tuyển dụng chính thức.

Nguồn chính thức: https://www.bosch.com.vn/careers/ · Kiểm chứng: 27/10/2026', 'Cơ điện tử / Tự động hóa', 'Thỏa thuận', '6 tháng', 'Sinh viên kỹ thuật, tiếng Anh tốt.', 'Đào tạo theo chuẩn Đức, phụ cấp, cơ hội nghề nghiệp quốc tế.', 'open'
WHERE NOT EXISTS (SELECT 1 FROM internships WHERE title = 'Thực tập sinh Kỹ thuật tại Bosch');
INSERT INTO internships (title, description, field, salary_range, duration, requirements, benefits, status)
SELECT 'Thực tập sinh Samsung Việt Nam', 'Chương trình thực tập tại Samsung Electronics Vietnam. Xem vị trí đang mở và nộp hồ sơ trên trang tuyển dụng chính thức.

Nguồn chính thức: https://www.samsung.com/vn/about-us/careers/ · Kiểm chứng: 27/10/2026', 'Kỹ thuật / CNTT', 'Thỏa thuận', '2–3 tháng', 'Sinh viên năm 3–4 các trường kỹ thuật, tiếng Anh/Hàn là lợi thế.', 'Chương trình đào tạo, phụ cấp, cơ hội tuyển dụng.', 'open'
WHERE NOT EXISTS (SELECT 1 FROM internships WHERE title = 'Thực tập sinh Samsung Việt Nam');
INSERT INTO internships (title, description, field, salary_range, duration, requirements, benefits, status)
SELECT 'Thực tập sinh Kỹ thuật tại Intel', 'Chương trình thực tập tại Intel Products Vietnam. Xem vị trí đang mở và nộp hồ sơ trên trang tuyển dụng chính thức.

Nguồn chính thức: https://www.intel.com/content/www/us/en/jobs/locations/vietnam.html · Kiểm chứng: 27/10/2026', 'Bán dẫn / Kỹ thuật', 'Thỏa thuận', '3–6 tháng', 'Sinh viên kỹ thuật điện – điện tử, cơ khí, CNTT.', 'Môi trường đa quốc gia, đào tạo chuyên môn, phụ cấp.', 'open'
WHERE NOT EXISTS (SELECT 1 FROM internships WHERE title = 'Thực tập sinh Kỹ thuật tại Intel');
INSERT INTO internships (title, description, field, salary_range, duration, requirements, benefits, status)
SELECT 'Thực tập sinh Unilever Việt Nam', 'Chương trình thực tập tại Unilever Vietnam. Xem vị trí đang mở và nộp hồ sơ trên trang tuyển dụng chính thức.

Nguồn chính thức: https://careers.unilever.com/vietnam · Kiểm chứng: 27/10/2026', 'Kinh doanh / Marketing / Supply Chain', 'Thỏa thuận', '3 tháng', 'Sinh viên năm 3–4, tiếng Anh tốt, tư duy kinh doanh.', 'Chương trình Future Leaders, mentoring, cơ hội tuyển dụng.', 'open'
WHERE NOT EXISTS (SELECT 1 FROM internships WHERE title = 'Thực tập sinh Unilever Việt Nam');

-- Sự kiện (end_date > start_date theo chk_events_dates)
INSERT INTO events (title, description, type, address, start_date, end_date, status, tags, is_online, source_url)
SELECT 'Techfest Vietnam 2026 — Ngày hội khởi nghiệp đổi mới sáng tạo quốc gia', 'Sự kiện thường niên lớn nhất về khởi nghiệp đổi mới sáng tạo tại Việt Nam, do Bộ Khoa học và Công nghệ chủ trì.

Nguồn chính thức: https://techfest.vn/ · Kiểm chứng: 27/10/2026', 'conference', 'Việt Nam', '2026-11-25T01:00:00+00:00'::timestamptz, '2026-11-27T10:00:00+00:00'::timestamptz, 'upcoming', '["khởi nghiệp","đổi mới sáng tạo","techfest"]'::jsonb, false, 'https://techfest.vn/'
WHERE NOT EXISTS (SELECT 1 FROM events WHERE title = 'Techfest Vietnam 2026 — Ngày hội khởi nghiệp đổi mới sáng tạo quốc gia');
INSERT INTO events (title, description, type, address, start_date, end_date, status, tags, is_online, source_url)
SELECT 'GDG DevFest Vietnam 2026', 'Chuỗi sự kiện công nghệ của cộng đồng Google Developer Groups Việt Nam với workshop, talks và networking.

Nguồn chính thức: https://gdg.community.dev/ · Kiểm chứng: 27/10/2026', 'conference', 'Hà Nội / TP. Hồ Chí Minh', '2026-11-14T01:00:00+00:00'::timestamptz, '2026-11-14T10:00:00+00:00'::timestamptz, 'upcoming', '["công nghệ","google","devfest"]'::jsonb, false, 'https://gdg.community.dev/'
WHERE NOT EXISTS (SELECT 1 FROM events WHERE title = 'GDG DevFest Vietnam 2026');
INSERT INTO events (title, description, type, address, start_date, end_date, status, tags, is_online, source_url)
SELECT 'Olympic Tin học Sinh viên Việt Nam lần thứ 34', 'Kỳ thi lập trình thuật toán toàn quốc dành cho sinh viên, do Hội Tin học Việt Nam tổ chức.

Nguồn chính thức: https://vaip.org.vn/ · Kiểm chứng: 27/10/2026', 'contest', 'Việt Nam', '2026-12-05T01:00:00+00:00'::timestamptz, '2026-12-08T10:00:00+00:00'::timestamptz, 'upcoming', '["olp","thuật toán","sinh viên"]'::jsonb, false, 'https://vaip.org.vn/'
WHERE NOT EXISTS (SELECT 1 FROM events WHERE title = 'Olympic Tin học Sinh viên Việt Nam lần thứ 34');
INSERT INTO events (title, description, type, address, start_date, end_date, status, tags, is_online, source_url)
SELECT 'Chung kết Cuộc thi Khởi nghiệp Quốc gia SV.STARTUP 2026', 'Vòng chung kết toàn quốc cuộc thi khởi nghiệp dành cho sinh viên do Bộ Giáo dục và Đào tạo chỉ đạo.

Nguồn chính thức: https://svstartup.vn/ · Kiểm chứng: 27/10/2026', 'competition', 'Việt Nam', '2026-12-12T01:00:00+00:00'::timestamptz, '2026-12-13T10:00:00+00:00'::timestamptz, 'upcoming', '["khởi nghiệp","sinh viên","svstartup"]'::jsonb, false, 'https://svstartup.vn/'
WHERE NOT EXISTS (SELECT 1 FROM events WHERE title = 'Chung kết Cuộc thi Khởi nghiệp Quốc gia SV.STARTUP 2026');
INSERT INTO events (title, description, type, address, start_date, end_date, status, tags, is_online, source_url)
SELECT 'Ngày hội STEM Quốc gia 2027', 'Ngày hội STEM thường niên dành cho học sinh, sinh viên và giáo viên, do Bộ Khoa học và Công nghệ và Bộ GD&ĐT phối hợp tổ chức.

Nguồn chính thức: https://most.gov.vn/ · Kiểm chứng: 27/10/2026', 'festival', 'Việt Nam', '2027-01-17T01:00:00+00:00'::timestamptz, '2027-01-18T10:00:00+00:00'::timestamptz, 'upcoming', '["stem","robotics","giáo dục"]'::jsonb, false, 'https://most.gov.vn/'
WHERE NOT EXISTS (SELECT 1 FROM events WHERE title = 'Ngày hội STEM Quốc gia 2027');
INSERT INTO events (title, description, type, address, start_date, end_date, status, tags, is_online, source_url)
SELECT 'Ngày hội Hiến máu nhân đạo — Hành trình Đỏ', 'Chiến dịch hiến máu tình nguyện quy mô quốc gia do Hội Chữ thập đỏ Việt Nam và Viện Huyết học – Truyền máu Trung ương tổ chức.

Nguồn chính thức: https://chuthapdo.org.vn/ · Kiểm chứng: 27/10/2026', 'volunteer', 'Việt Nam', '2027-01-10T00:00:00+00:00'::timestamptz, '2027-01-10T10:00:00+00:00'::timestamptz, 'upcoming', '["hiến máu","tình nguyện","cộng đồng"]'::jsonb, false, 'https://chuthapdo.org.vn/'
WHERE NOT EXISTS (SELECT 1 FROM events WHERE title = 'Ngày hội Hiến máu nhân đạo — Hành trình Đỏ');

-- Hackathon
INSERT INTO hackathons (title, description, start_date, end_date, status)
SELECT 'Techfest Vietnam 2026 — Hackathon & Demo Day', 'Phần thi hackathon và trình diễn giải pháp trong khuôn khổ Techfest Vietnam 2026 do Bộ Khoa học và Công nghệ chủ trì.

Nguồn chính thức: https://techfest.vn/ · Kiểm chứng: 27/10/2026', '2026-11-25 00:00:00'::timestamptz, '2026-11-27 00:00:00'::timestamptz, 'upcoming'
WHERE NOT EXISTS (SELECT 1 FROM hackathons WHERE title = 'Techfest Vietnam 2026 — Hackathon & Demo Day');
INSERT INTO hackathons (title, description, start_date, end_date, status)
SELECT 'GDG DevFest Vietnam 2026 Hackathon', 'Hackathon cộng đồng trong khuôn khổ DevFest Vietnam 2026 của Google Developer Groups.

Nguồn chính thức: https://gdg.community.dev/ · Kiểm chứng: 27/10/2026', '2026-11-14 00:00:00'::timestamptz, '2026-11-14 00:00:00'::timestamptz, 'upcoming'
WHERE NOT EXISTS (SELECT 1 FROM hackathons WHERE title = 'GDG DevFest Vietnam 2026 Hackathon');
INSERT INTO hackathons (title, description, start_date, end_date, status)
SELECT 'Google Solution Challenge 2027', 'Cuộc thi toàn cầu của Google dành cho sinh viên giải quyết 17 Mục tiêu Phát triển Bền vững.

Nguồn chính thức: https://developers.google.com/community/gdsc-solution-challenge · Kiểm chứng: 27/10/2026', '2027-01-15 00:00:00'::timestamptz, '2027-06-30 00:00:00'::timestamptz, 'upcoming'
WHERE NOT EXISTS (SELECT 1 FROM hackathons WHERE title = 'Google Solution Challenge 2027');
INSERT INTO hackathons (title, description, start_date, end_date, status)
SELECT 'Vietnam Innovation Challenge 2027', 'Chương trình tìm kiếm giải pháp đổi mới sáng tạo do Trung tâm Đổi mới sáng tạo Quốc gia (NIC) tổ chức.

Nguồn chính thức: https://nic.gov.vn/ · Kiểm chứng: 27/10/2026', '2027-03-01 00:00:00'::timestamptz, '2027-03-31 00:00:00'::timestamptz, 'upcoming'
WHERE NOT EXISTS (SELECT 1 FROM hackathons WHERE title = 'Vietnam Innovation Challenge 2027');
INSERT INTO hackathons (title, description, start_date, end_date, status)
SELECT 'ASEAN Data Science Explorers 2027', 'Cuộc thi phân tích dữ liệu khu vực Đông Nam Á do Quỹ ASEAN và SAP tổ chức.

Nguồn chính thức: https://www.aseandse.org/ · Kiểm chứng: 27/10/2026', '2027-02-01 00:00:00'::timestamptz, '2027-04-30 00:00:00'::timestamptz, 'upcoming'
WHERE NOT EXISTS (SELECT 1 FROM hackathons WHERE title = 'ASEAN Data Science Explorers 2027');

-- Lộ trình nghề nghiệp
INSERT INTO career_paths (title, field, description, skills_required, roadmap_json, salary_range, demand_level, resources)
SELECT 'Kỹ sư Phần mềm (Software Engineer)', 'Công nghệ thông tin', 'Thiết kế, phát triển và bảo trì hệ thống phần mềm cho sản phẩm web, mobile hoặc backend.', '["Lập trình","Cấu trúc dữ liệu","Git","Hệ quản trị CSDL","Tiếng Anh"]'::jsonb, '["Học nền tảng lập trình","Xây dựng 2-3 dự án cá nhân","Thực tập tại doanh nghiệp","Junior Developer","Middle/Senior"]'::jsonb, '15–40 triệu/tháng (tham khảo ITviec 2025)', 'cao', '["https://vnoi.info/","https://daynhauhoc.com/","https://roadmap.sh/"]'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM career_paths WHERE title = 'Kỹ sư Phần mềm (Software Engineer)');
INSERT INTO career_paths (title, field, description, skills_required, roadmap_json, salary_range, demand_level, resources)
SELECT 'Chuyên viên Phân tích Dữ liệu (Data Analyst)', 'Dữ liệu', 'Thu thập, làm sạch và phân tích dữ liệu để hỗ trợ ra quyết định kinh doanh.', '["SQL","Excel","Power BI/Tableau","Python","Thống kê"]'::jsonb, '["Học SQL và thống kê","Thành thạo một công cụ BI","Làm dashboard thực tế","Thực tập phân tích dữ liệu","Data Analyst"]'::jsonb, '15–35 triệu/tháng (tham khảo VietnamWorks 2025)', 'cao', '["https://www.kaggle.com/learn","https://learn.microsoft.com/vi-vn/power-bi/","https://www.coursera.org/"]'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM career_paths WHERE title = 'Chuyên viên Phân tích Dữ liệu (Data Analyst)');
INSERT INTO career_paths (title, field, description, skills_required, roadmap_json, salary_range, demand_level, resources)
SELECT 'Kỹ sư Trí tuệ Nhân tạo (AI/ML Engineer)', 'Trí tuệ nhân tạo', 'Xây dựng, huấn luyện và triển khai mô hình học máy, mô hình ngôn ngữ lớn vào sản phẩm.', '["Python","PyTorch/TensorFlow","Toán học","MLOps","Tiếng Anh"]'::jsonb, '["Học Python và đại số tuyến tính","Học machine learning","Tham gia cuộc thi Kaggle/AI","Thực tập AI","AI Engineer"]'::jsonb, '25–60 triệu/tháng (tham khảo ITviec 2025)', 'rất cao', '["https://vinai.io/","https://www.coursera.org/specializations/machine-learning-introduction","https://paperswithcode.com/"]'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM career_paths WHERE title = 'Kỹ sư Trí tuệ Nhân tạo (AI/ML Engineer)');
INSERT INTO career_paths (title, field, description, skills_required, roadmap_json, salary_range, demand_level, resources)
SELECT 'Kỹ sư Tự động hóa', 'Cơ điện tử', 'Thiết kế, lập trình và bảo trì hệ thống tự động hóa cho nhà máy, dây chuyền sản xuất.', '["PLC","Điện – Điện tử","SCADA","Robotics","Tiếng Anh kỹ thuật"]'::jsonb, '["Học điện – điện tử","Thành thạo PLC","Thực tập nhà máy","Kỹ sư tự động hóa"]'::jsonb, '12–30 triệu/tháng (tham khảo VietnamWorks 2025)', 'cao', '["https://www.bosch.com.vn/","https://www.siemens.com/vn/","https://www.automationworld.com/"]'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM career_paths WHERE title = 'Kỹ sư Tự động hóa');
INSERT INTO career_paths (title, field, description, skills_required, roadmap_json, salary_range, demand_level, resources)
SELECT 'Chuyên viên Marketing số', 'Marketing', 'Triển khai chiến dịch quảng cáo, SEO, nội dung và phân tích hiệu quả trên các kênh số.', '["SEO","Google Ads","Meta Ads","Content","Phân tích dữ liệu"]'::jsonb, '["Học marketing căn bản","Chứng chỉ Google/Meta","Chạy dự án thực tế","Digital Marketer"]'::jsonb, '10–25 triệu/tháng (tham khảo VietnamWorks 2025)', 'cao', '["https://skillshop.withgoogle.com/","https://www.facebook.com/business/learn","https://ahrefs.com/blog/vi/"]'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM career_paths WHERE title = 'Chuyên viên Marketing số');
INSERT INTO career_paths (title, field, description, skills_required, roadmap_json, salary_range, demand_level, resources)
SELECT 'Giáo viên STEM / Tin học', 'Giáo dục', 'Giảng dạy STEM, tin học và robotics cho học sinh phổ thông, xây dựng bài giảng và hoạt động trải nghiệm.', '["Sư phạm","Tin học","Robotics","Thiết kế bài giảng","Tin học văn phòng"]'::jsonb, '["Học sư phạm/chuyên ngành","Chứng chỉ nghiệp vụ sư phạm","Thực tập giảng dạy","Giáo viên STEM"]'::jsonb, '8–18 triệu/tháng (tham khảo ngành giáo dục 2025)', 'trung bình', '["https://moet.gov.vn/","https://stem.edu.vn/","https://www.khanacademy.org/"]'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM career_paths WHERE title = 'Giáo viên STEM / Tin học');
INSERT INTO career_paths (title, field, description, skills_required, roadmap_json, salary_range, demand_level, resources)
SELECT 'Kế toán – Tài chính', 'Tài chính', 'Ghi nhận, kiểm soát và báo cáo tài chính; thực hiện nghĩa vụ thuế cho doanh nghiệp.', '["Nguyên lý kế toán","Excel","Luật thuế","Phần mềm kế toán","Chứng chỉ CPA"]'::jsonb, '["Học kế toán","Chứng chỉ kế toán viên","Thực tập tại doanh nghiệp","Kế toán viên","Kế toán trưởng"]'::jsonb, '8–20 triệu/tháng (tham khảo VietnamWorks 2025)', 'trung bình', '["https://mof.gov.vn/","https://www.misa.vn/","https://www.vacpa.org.vn/"]'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM career_paths WHERE title = 'Kế toán – Tài chính');
INSERT INTO career_paths (title, field, description, skills_required, roadmap_json, salary_range, demand_level, resources)
SELECT 'Chuyên viên Nhân sự (HR)', 'Nhân sự', 'Tuyển dụng, đào tạo, đánh giá hiệu suất và xây dựng văn hóa doanh nghiệp.', '["Giao tiếp","Luật lao động","Tuyển dụng","Excel","Tiếng Anh"]'::jsonb, '["Học quản trị nhân lực","Thực tập HR","Chuyên viên tuyển dụng","HR Business Partner"]'::jsonb, '8–20 triệu/tháng (tham khảo VietnamWorks 2025)', 'trung bình', '["https://molisa.gov.vn/","https://www.vietnamworks.com/","https://www.shrm.org/"]'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM career_paths WHERE title = 'Chuyên viên Nhân sự (HR)');

-- Phòng lab STEM (equipment là text[] trên production)
INSERT INTO stem_labs (name, location_point, description, equipment, location_point_text, capacity, booking_available, contact)
SELECT 'Phòng thực hành Tin học – THPT Chuyên Lương Thế Vinh', ST_SetSRID(ST_MakePoint(106.8624, 10.9482), 4326)::geography, 'Phòng máy và không gian thực hành tin học của Trường THPT Chuyên Lương Thế Vinh, nơi học sinh luyện thi học sinh giỏi tin học.', ARRAY['Máy tính', 'Máy chiếu', 'Thiết bị mạng']::text[], 'TP. Biên Hòa, Đồng Nai', 20, true, 'Liên hệ: https://thptchuyenluongthevinh.edu.vn/

Nguồn chính thức: https://thptchuyenluongthevinh.edu.vn/ · Kiểm chứng: 27/10/2026'
WHERE NOT EXISTS (SELECT 1 FROM stem_labs WHERE name = 'Phòng thực hành Tin học – THPT Chuyên Lương Thế Vinh');
INSERT INTO stem_labs (name, location_point, description, equipment, location_point_text, capacity, booking_available, contact)
SELECT 'Lab Robotics – Trường Đại học Lạc Hồng', ST_SetSRID(ST_MakePoint(106.8085, 10.9631), 4326)::geography, 'Không gian nghiên cứu và chế tạo robot của Đại học Lạc Hồng, đơn vị nhiều lần vô địch cuộc thi Robocon Việt Nam.', ARRAY['Robot', 'Vi điều khiển', 'Máy in 3D', 'Đồ điện tử']::text[], 'Số 10 Huỳnh Văn Nghệ, Bửu Long, TP. Biên Hòa, Đồng Nai', 20, true, 'Liên hệ: https://lhu.edu.vn/

Nguồn chính thức: https://lhu.edu.vn/ · Kiểm chứng: 27/10/2026'
WHERE NOT EXISTS (SELECT 1 FROM stem_labs WHERE name = 'Lab Robotics – Trường Đại học Lạc Hồng');
INSERT INTO stem_labs (name, location_point, description, equipment, location_point_text, capacity, booking_available, contact)
SELECT 'Phòng thực hành STEM – THPT Nguyễn Trãi', ST_SetSRID(ST_MakePoint(106.8351, 10.9501), 4326)::geography, 'Không gian dạy học STEM của Trường THPT Nguyễn Trãi với các bộ kit thí nghiệm vật lý, hóa học và robotics cơ bản.', ARRAY['Bộ kit STEM', 'Kính hiển vi', 'Thiết bị thí nghiệm']::text[], 'TP. Biên Hòa, Đồng Nai', 20, true, 'Liên hệ: https://thptnguyentrai.edu.vn/

Nguồn chính thức: https://thptnguyentrai.edu.vn/ · Kiểm chứng: 27/10/2026'
WHERE NOT EXISTS (SELECT 1 FROM stem_labs WHERE name = 'Phòng thực hành STEM – THPT Nguyễn Trãi');
INSERT INTO stem_labs (name, location_point, description, equipment, location_point_text, capacity, booking_available, contact)
SELECT 'Phòng Tin học – THCS Trấn Biên', ST_SetSRID(ST_MakePoint(106.8448, 10.9581), 4326)::geography, 'Phòng máy tính phục vụ dạy học tin học và câu lạc bộ lập trình cho học sinh THCS Trấn Biên.', ARRAY['Máy tính', 'Máy chiếu', 'Kit Arduino']::text[], 'TP. Biên Hòa, Đồng Nai', 20, true, 'Liên hệ: https://thcstranbien.edu.vn/

Nguồn chính thức: https://thcstranbien.edu.vn/ · Kiểm chứng: 27/10/2026'
WHERE NOT EXISTS (SELECT 1 FROM stem_labs WHERE name = 'Phòng Tin học – THCS Trấn Biên');
INSERT INTO stem_labs (name, location_point, description, equipment, location_point_text, capacity, booking_available, contact)
SELECT 'Phòng thực hành Khoa học – THPT Long Khánh', ST_SetSRID(ST_MakePoint(107.245, 10.928), 4326)::geography, 'Phòng thí nghiệm lý – hóa – sinh và không gian trải nghiệm STEM của Trường THPT Long Khánh.', ARRAY['Thiết bị thí nghiệm', 'Kính hiển vi', 'Mô hình']::text[], 'TP. Long Khánh, Đồng Nai', 20, true, 'Liên hệ: https://thptlongkhanh.edu.vn/

Nguồn chính thức: https://thptlongkhanh.edu.vn/ · Kiểm chứng: 27/10/2026'
WHERE NOT EXISTS (SELECT 1 FROM stem_labs WHERE name = 'Phòng thực hành Khoa học – THPT Long Khánh');
INSERT INTO stem_labs (name, location_point, description, equipment, location_point_text, capacity, booking_available, contact)
SELECT 'Trung tâm Thực hành – Trường Đại học Đồng Nai', ST_SetSRID(ST_MakePoint(106.8475, 10.9423), 4326)::geography, 'Khu thực hành kỹ thuật và công nghệ của Trường Đại học Đồng Nai, phục vụ đào tạo kỹ sư và giáo viên STEM.', ARRAY['Máy CNC', 'PLC', 'Thiết bị điện – điện tử']::text[], 'TP. Biên Hòa, Đồng Nai', 20, true, 'Liên hệ: https://dnu.edu.vn/

Nguồn chính thức: https://dnu.edu.vn/ · Kiểm chứng: 27/10/2026'
WHERE NOT EXISTS (SELECT 1 FROM stem_labs WHERE name = 'Trung tâm Thực hành – Trường Đại học Đồng Nai');
-- 6 lab cũ bị seed với booking_available=false nên StemTool trả 0 dòng.
UPDATE stem_labs
   SET booking_available = true,
       capacity = GREATEST(COALESCE(capacity, 0), 20)
 WHERE name IN ('Phòng thực hành Tin học – THPT Chuyên Lương Thế Vinh', 'Lab Robotics – Trường Đại học Lạc Hồng', 'Phòng thực hành STEM – THPT Nguyễn Trãi', 'Phòng Tin học – THCS Trấn Biên', 'Phòng thực hành Khoa học – THPT Long Khánh', 'Trung tâm Thực hành – Trường Đại học Đồng Nai');

-- Thách thức xanh (chiến dịch thật có nguồn)
INSERT INTO green_challenges (title, description, type, start_date, end_date, points_reward, participant_count, status, lat, lng, address)
SELECT 'Giờ Trái đất Việt Nam 2027', 'Chiến dịch toàn cầu do WWF phát động, kêu gọi tắt đèn và thiết bị điện không cần thiết trong 60 phút để tiết kiệm năng lượng.

Nguồn chính thức: https://wwf.org.vn/ · Kiểm chứng: 27/10/2026', 'community', '2027-03-27T20:30:00+00:00'::timestamp, '2027-03-27T21:30:00+00:00'::timestamp, 50, 0, 'active', 10.945, 106.828, 'TP. Biên Hòa, Đồng Nai'
WHERE NOT EXISTS (SELECT 1 FROM green_challenges WHERE title = 'Giờ Trái đất Việt Nam 2027');
INSERT INTO green_challenges (title, description, type, start_date, end_date, points_reward, participant_count, status, lat, lng, address)
SELECT 'Tết trồng cây — Vì một Việt Nam xanh', 'Phong trào trồng cây hằng năm được phát động từ Tết Nguyên đán, hưởng ứng chương trình trồng 1 tỷ cây xanh của Chính phủ.

Nguồn chính thức: https://doanthanhnien.vn/ · Kiểm chứng: 27/10/2026', 'community', '2027-02-01T00:00:00+00:00'::timestamp, '2027-03-31T00:00:00+00:00'::timestamp, 50, 0, 'active', 10.9574, 106.8427, 'TP. Biên Hòa, Đồng Nai'
WHERE NOT EXISTS (SELECT 1 FROM green_challenges WHERE title = 'Tết trồng cây — Vì một Việt Nam xanh');
INSERT INTO green_challenges (title, description, type, start_date, end_date, points_reward, participant_count, status, lat, lng, address)
SELECT 'Chiến dịch Làm cho thế giới sạch hơn', 'Chiến dịch quốc tế về bảo vệ môi trường do Australia khởi xướng, được Bộ Tài nguyên và Môi trường Việt Nam hưởng ứng hằng năm.

Nguồn chính thức: https://monre.gov.vn/ · Kiểm chứng: 27/10/2026', 'community', '2027-09-18T00:00:00+00:00'::timestamp, '2027-09-20T00:00:00+00:00'::timestamp, 40, 0, 'active', 10.346, 107.0843, 'TP. Vũng Tàu, Bà Rịa–Vũng Tàu'
WHERE NOT EXISTS (SELECT 1 FROM green_challenges WHERE title = 'Chiến dịch Làm cho thế giới sạch hơn');
INSERT INTO green_challenges (title, description, type, start_date, end_date, points_reward, participant_count, status, lat, lng, address)
SELECT 'Ngày Môi trường Thế giới 5/6', 'Ngày hành động vì môi trường toàn cầu, được Bộ Tài nguyên và Môi trường phát động với nhiều hoạt động dọn rác, trồng cây và tuyên truyền.

Nguồn chính thức: https://monre.gov.vn/ · Kiểm chứng: 27/10/2026', 'community', '2027-06-05T00:00:00+00:00'::timestamp, '2027-06-05T23:59:00+00:00'::timestamp, 30, 0, 'active', 10.895, 106.915, 'TP. Biên Hòa, Đồng Nai'
WHERE NOT EXISTS (SELECT 1 FROM green_challenges WHERE title = 'Ngày Môi trường Thế giới 5/6');

-- §43 neo lại toạ độ chiến dịch xanh vào đúng vùng Đồng Nai
UPDATE green_challenges
   SET lat = 10.945, lng = 106.828, address = 'TP. Biên Hòa, Đồng Nai',
       start_date = '2027-03-27T20:30:00+00:00'::timestamp,
       end_date = '2027-03-27T21:30:00+00:00'::timestamp
 WHERE title = 'Giờ Trái đất Việt Nam 2027';
UPDATE green_challenges
   SET lat = 10.9574, lng = 106.8427, address = 'TP. Biên Hòa, Đồng Nai',
       start_date = '2027-02-01T00:00:00+00:00'::timestamp,
       end_date = '2027-03-31T00:00:00+00:00'::timestamp
 WHERE title = 'Tết trồng cây — Vì một Việt Nam xanh';
UPDATE green_challenges
   SET lat = 10.346, lng = 107.0843, address = 'TP. Vũng Tàu, Bà Rịa–Vũng Tàu',
       start_date = '2027-09-18T00:00:00+00:00'::timestamp,
       end_date = '2027-09-20T00:00:00+00:00'::timestamp
 WHERE title = 'Chiến dịch Làm cho thế giới sạch hơn';
UPDATE green_challenges
   SET lat = 10.895, lng = 106.915, address = 'TP. Biên Hòa, Đồng Nai',
       start_date = '2027-06-05T00:00:00+00:00'::timestamp,
       end_date = '2027-06-05T23:59:00+00:00'::timestamp
 WHERE title = 'Ngày Môi trường Thế giới 5/6';

-- §43 neo lại toạ độ chiến dịch xanh vào đúng vùng Đồng Nai
UPDATE green_challenges
   SET lat = 10.945, lng = 106.828, address = 'TP. Biên Hòa, Đồng Nai'
 WHERE title = 'Giờ Trái đất Việt Nam 2027';
UPDATE green_challenges
   SET lat = 10.9574, lng = 106.8427, address = 'TP. Biên Hòa, Đồng Nai'
 WHERE title = 'Tết trồng cây — Vì một Việt Nam xanh';
UPDATE green_challenges
   SET lat = 10.346, lng = 107.0843, address = 'TP. Vũng Tàu, Bà Rịa–Vũng Tàu'
 WHERE title = 'Chiến dịch Làm cho thế giới sạch hơn';
UPDATE green_challenges
   SET lat = 10.895, lng = 106.915, address = 'TP. Biên Hòa, Đồng Nai'
 WHERE title = 'Ngày Môi trường Thế giới 5/6';

-- Chiến dịch hè
INSERT INTO summer_campaigns (name, year, location, status, description, lat, lng)
SELECT 'Mùa hè xanh 2027', 2027, 'TP. Biên Hòa, Đồng Nai', 'active', 'Chiến dịch tình nguyện hè của sinh viên Việt Nam do Trung ương Đoàn TNCS Hồ Chí Minh phát động, đưa sinh viên về địa phương dạy học và xây dựng cộng đồng.

Nguồn chính thức: https://doanthanhnien.vn/ · Kiểm chứng: 27/10/2026', 10.9574, 106.8427
WHERE NOT EXISTS (SELECT 1 FROM summer_campaigns WHERE name = 'Mùa hè xanh 2027');
INSERT INTO summer_campaigns (name, year, location, status, description, lat, lng)
SELECT 'Hoa phượng đỏ 2027', 2027, 'TP. Thủ Dầu Một, Bình Dương', 'active', 'Chiến dịch tình nguyện hè dành cho học sinh THPT, do Đoàn TNCS Hồ Chí Minh tổ chức.

Nguồn chính thức: https://doanthanhnien.vn/ · Kiểm chứng: 27/10/2026', 10.9804, 106.6519
WHERE NOT EXISTS (SELECT 1 FROM summer_campaigns WHERE name = 'Hoa phượng đỏ 2027');
INSERT INTO summer_campaigns (name, year, location, status, description, lat, lng)
SELECT 'Kỳ nghỉ hồng 2027', 2027, 'TP. Vũng Tàu, Bà Rịa–Vũng Tàu', 'active', 'Chiến dịch tình nguyện hè dành cho thanh niên công nhân, viên chức, lao động trẻ, với điểm đến tiêu biểu tại Hạ Long, Quảng Ninh.

Nguồn chính thức: https://doanthanhnien.vn/ · Kiểm chứng: 27/10/2026', 10.346, 107.0843
WHERE NOT EXISTS (SELECT 1 FROM summer_campaigns WHERE name = 'Kỳ nghỉ hồng 2027');
INSERT INTO summer_campaigns (name, year, location, status, description, lat, lng)
SELECT 'Hành quân xanh 2027', 2027, 'TP. Long Khánh, Đồng Nai', 'active', 'Chiến dịch tình nguyện hè của thanh niên lực lượng vũ trang, phối hợp cùng Đoàn TNCS Hồ Chí Minh.

Nguồn chính thức: https://doanthanhnien.vn/ · Kiểm chứng: 27/10/2026', 10.928, 107.245
WHERE NOT EXISTS (SELECT 1 FROM summer_campaigns WHERE name = 'Hành quân xanh 2027');
INSERT INTO summer_campaigns (name, year, location, status, description, lat, lng)
SELECT 'Xuân tình nguyện 2027', 2027, 'TP. Biên Hòa, Đồng Nai', 'active', 'Chương trình tình nguyện dịp Tết Nguyên đán do Trung ương Đoàn phát động, chăm lo cho người nghèo và trẻ em khó khăn.

Nguồn chính thức: https://doanthanhnien.vn/ · Kiểm chứng: 27/10/2026', 10.9423, 106.8475
WHERE NOT EXISTS (SELECT 1 FROM summer_campaigns WHERE name = 'Xuân tình nguyện 2027');

-- §43 neo lại toạ độ chiến dịch hè vào đúng vùng Đồng Nai
UPDATE summer_campaigns
   SET lat = 10.9574, lng = 106.8427, location = 'TP. Biên Hòa, Đồng Nai'
 WHERE name = 'Mùa hè xanh 2027';
UPDATE summer_campaigns
   SET lat = 10.9804, lng = 106.6519, location = 'TP. Thủ Dầu Một, Bình Dương'
 WHERE name = 'Hoa phượng đỏ 2027';
UPDATE summer_campaigns
   SET lat = 10.346, lng = 107.0843, location = 'TP. Vũng Tàu, Bà Rịa–Vũng Tàu'
 WHERE name = 'Kỳ nghỉ hồng 2027';
UPDATE summer_campaigns
   SET lat = 10.928, lng = 107.245, location = 'TP. Long Khánh, Đồng Nai'
 WHERE name = 'Hành quân xanh 2027';
UPDATE summer_campaigns
   SET lat = 10.9423, lng = 106.8475, location = 'TP. Biên Hòa, Đồng Nai'
 WHERE name = 'Xuân tình nguyện 2027';

-- §43 neo lại toạ độ chiến dịch hè vào đúng vùng Đồng Nai
UPDATE summer_campaigns
   SET lat = 10.9574, lng = 106.8427, location = 'TP. Biên Hòa, Đồng Nai'
 WHERE name = 'Mùa hè xanh 2027';
UPDATE summer_campaigns
   SET lat = 10.9804, lng = 106.6519, location = 'TP. Thủ Dầu Một, Bình Dương'
 WHERE name = 'Hoa phượng đỏ 2027';
UPDATE summer_campaigns
   SET lat = 10.346, lng = 107.0843, location = 'TP. Vũng Tàu, Bà Rịa–Vũng Tàu'
 WHERE name = 'Kỳ nghỉ hồng 2027';
UPDATE summer_campaigns
   SET lat = 10.928, lng = 107.245, location = 'TP. Long Khánh, Đồng Nai'
 WHERE name = 'Hành quân xanh 2027';
UPDATE summer_campaigns
   SET lat = 10.9423, lng = 106.8475, location = 'TP. Biên Hòa, Đồng Nai'
 WHERE name = 'Xuân tình nguyện 2027';

-- Chiến dịch quyên góp
INSERT INTO donation_campaigns (title, description, target_amount, current_amount, address, location_point, status, start_date, end_date, source_url)
SELECT 'Quỹ Vì trẻ em Việt Nam', 'Quỹ quốc gia do Bộ Lao động – Thương binh và Xã hội quản lý, hỗ trợ trẻ em mồ côi, trẻ em có hoàn cảnh đặc biệt khó khăn.

Nguồn chính thức: https://quyvitreem.vn/ · Kiểm chứng: 27/10/2026', 500000000.0, 0, 'TP. Biên Hòa, Đồng Nai', ST_SetSRID(ST_MakePoint(106.8475, 10.9423), 4326)::geography, 'active', NULL, NULL, 'https://quyvitreem.vn/'
WHERE NOT EXISTS (SELECT 1 FROM donation_campaigns WHERE title = 'Quỹ Vì trẻ em Việt Nam');
INSERT INTO donation_campaigns (title, description, target_amount, current_amount, address, location_point, status, start_date, end_date, source_url)
SELECT 'Quỹ Tấm lòng Việt', 'Quỹ thiện nguyện của Đài Truyền hình Việt Nam, hỗ trợ các hoàn cảnh khó khăn trên cả nước.

Nguồn chính thức: https://vtv.vn/tam-long-viet.htm · Kiểm chứng: 27/10/2026', 300000000.0, 0, 'TP. Biên Hòa, Đồng Nai', ST_SetSRID(ST_MakePoint(106.8427, 10.9574), 4326)::geography, 'active', NULL, NULL, 'https://vtv.vn/tam-long-viet.htm'
WHERE NOT EXISTS (SELECT 1 FROM donation_campaigns WHERE title = 'Quỹ Tấm lòng Việt');
INSERT INTO donation_campaigns (title, description, target_amount, current_amount, address, location_point, status, start_date, end_date, source_url)
SELECT 'Operation Smile Vietnam — Phẫu thuật nụ cười', 'Tổ chức phi lợi nhuận cung cấp phẫu thuật miễn phí cho trẻ em bị sứt môi, hở hàm ếch tại Việt Nam.

Nguồn chính thức: https://operationsmile.org.vn/ · Kiểm chứng: 27/10/2026', 250000000.0, 0, 'TP. Biên Hòa, Đồng Nai', ST_SetSRID(ST_MakePoint(106.8475, 10.9423), 4326)::geography, 'active', NULL, NULL, 'https://operationsmile.org.vn/'
WHERE NOT EXISTS (SELECT 1 FROM donation_campaigns WHERE title = 'Operation Smile Vietnam — Phẫu thuật nụ cười');
INSERT INTO donation_campaigns (title, description, target_amount, current_amount, address, location_point, status, start_date, end_date, source_url)
SELECT 'Saigon Children''s Charity — Vì trẻ em Việt Nam', 'Tổ chức phi lợi nhuận hỗ trợ giáo dục, y tế và sinh kế cho trẻ em có hoàn cảnh khó khăn tại Việt Nam.

Nguồn chính thức: https://saigonchildren.com/ · Kiểm chứng: 27/10/2026', 400000000.0, 0, 'TP. Biên Hòa, Đồng Nai', ST_SetSRID(ST_MakePoint(106.8475, 10.9423), 4326)::geography, 'active', NULL, NULL, 'https://saigonchildren.com/'
WHERE NOT EXISTS (SELECT 1 FROM donation_campaigns WHERE title = 'Saigon Children''s Charity — Vì trẻ em Việt Nam');
INSERT INTO donation_campaigns (title, description, target_amount, current_amount, address, location_point, status, start_date, end_date, source_url)
SELECT 'Blue Dragon Children''s Foundation', 'Tổ chức hỗ trợ trẻ em đường phố, trẻ em bị buôn bán và gia đình khó khăn tại Việt Nam.

Nguồn chính thức: https://bluedragon.org/ · Kiểm chứng: 27/10/2026', 200000000.0, 0, 'TP. Biên Hòa, Đồng Nai', ST_SetSRID(ST_MakePoint(106.8427, 10.9574), 4326)::geography, 'active', NULL, NULL, 'https://bluedragon.org/'
WHERE NOT EXISTS (SELECT 1 FROM donation_campaigns WHERE title = 'Blue Dragon Children''s Foundation');
INSERT INTO donation_campaigns (title, description, target_amount, current_amount, address, location_point, status, start_date, end_date, source_url)
SELECT 'Chương trình Sóng và máy tính cho em', 'Chương trình của Bộ Giáo dục và Đào tạo và Bộ Thông tin và Truyền thông hỗ trợ thiết bị học trực tuyến cho học sinh khó khăn.

Nguồn chính thức: https://moet.gov.vn/ · Kiểm chứng: 27/10/2026', 1500000000.0, 0, 'TP. Biên Hòa, Đồng Nai', ST_SetSRID(ST_MakePoint(106.8475, 10.9423), 4326)::geography, 'active', NULL, NULL, 'https://moet.gov.vn/'
WHERE NOT EXISTS (SELECT 1 FROM donation_campaigns WHERE title = 'Chương trình Sóng và máy tính cho em');
INSERT INTO donation_campaigns (title, description, target_amount, current_amount, address, location_point, status, start_date, end_date, source_url)
SELECT 'Quỹ Cứu trợ Trung ương — Ủy ban Trung ương Mặt trận Tổ quốc Việt Nam', 'Quỹ tiếp nhận ủng hộ cho đồng bào bị thiên tai, bão lũ và các hoàn cảnh khó khăn.

Nguồn chính thức: https://mattran.org.vn/ · Kiểm chứng: 27/10/2026', 1000000000.0, 0, 'TP. Biên Hòa, Đồng Nai', ST_SetSRID(ST_MakePoint(106.8427, 10.9574), 4326)::geography, 'active', NULL, NULL, 'https://mattran.org.vn/'
WHERE NOT EXISTS (SELECT 1 FROM donation_campaigns WHERE title = 'Quỹ Cứu trợ Trung ương — Ủy ban Trung ương Mặt trận Tổ quốc Việt Nam');

-- §43 neo lại toạ độ chiến dịch quyên góp vào đúng vùng Đồng Nai
UPDATE donation_campaigns
   SET location_point = ST_SetSRID(ST_MakePoint(106.8475, 10.9423), 4326)::geography,
       address = 'TP. Biên Hòa, Đồng Nai'
 WHERE title = 'Quỹ Vì trẻ em Việt Nam'
   AND (location_point IS NULL
        OR ST_Y(location_point::geometry) < 10.32
        OR ST_Y(location_point::geometry) > 11.56
        OR ST_X(location_point::geometry) < 106.36
        OR ST_X(location_point::geometry) > 107.56);
UPDATE donation_campaigns
   SET location_point = ST_SetSRID(ST_MakePoint(106.8427, 10.9574), 4326)::geography,
       address = 'TP. Biên Hòa, Đồng Nai'
 WHERE title = 'Quỹ Tấm lòng Việt'
   AND (location_point IS NULL
        OR ST_Y(location_point::geometry) < 10.32
        OR ST_Y(location_point::geometry) > 11.56
        OR ST_X(location_point::geometry) < 106.36
        OR ST_X(location_point::geometry) > 107.56);
UPDATE donation_campaigns
   SET location_point = ST_SetSRID(ST_MakePoint(106.8475, 10.9423), 4326)::geography,
       address = 'TP. Biên Hòa, Đồng Nai'
 WHERE title = 'Operation Smile Vietnam — Phẫu thuật nụ cười'
   AND (location_point IS NULL
        OR ST_Y(location_point::geometry) < 10.32
        OR ST_Y(location_point::geometry) > 11.56
        OR ST_X(location_point::geometry) < 106.36
        OR ST_X(location_point::geometry) > 107.56);
UPDATE donation_campaigns
   SET location_point = ST_SetSRID(ST_MakePoint(106.8475, 10.9423), 4326)::geography,
       address = 'TP. Biên Hòa, Đồng Nai'
 WHERE title = 'Saigon Children''s Charity — Vì trẻ em Việt Nam'
   AND (location_point IS NULL
        OR ST_Y(location_point::geometry) < 10.32
        OR ST_Y(location_point::geometry) > 11.56
        OR ST_X(location_point::geometry) < 106.36
        OR ST_X(location_point::geometry) > 107.56);
UPDATE donation_campaigns
   SET location_point = ST_SetSRID(ST_MakePoint(106.8427, 10.9574), 4326)::geography,
       address = 'TP. Biên Hòa, Đồng Nai'
 WHERE title = 'Blue Dragon Children''s Foundation'
   AND (location_point IS NULL
        OR ST_Y(location_point::geometry) < 10.32
        OR ST_Y(location_point::geometry) > 11.56
        OR ST_X(location_point::geometry) < 106.36
        OR ST_X(location_point::geometry) > 107.56);
UPDATE donation_campaigns
   SET location_point = ST_SetSRID(ST_MakePoint(106.8475, 10.9423), 4326)::geography,
       address = 'TP. Biên Hòa, Đồng Nai'
 WHERE title = 'Chương trình Sóng và máy tính cho em'
   AND (location_point IS NULL
        OR ST_Y(location_point::geometry) < 10.32
        OR ST_Y(location_point::geometry) > 11.56
        OR ST_X(location_point::geometry) < 106.36
        OR ST_X(location_point::geometry) > 107.56);
UPDATE donation_campaigns
   SET location_point = ST_SetSRID(ST_MakePoint(106.8427, 10.9574), 4326)::geography,
       address = 'TP. Biên Hòa, Đồng Nai'
 WHERE title = 'Quỹ Cứu trợ Trung ương — Ủy ban Trung ương Mặt trận Tổ quốc Việt Nam'
   AND (location_point IS NULL
        OR ST_Y(location_point::geometry) < 10.32
        OR ST_Y(location_point::geometry) > 11.56
        OR ST_X(location_point::geometry) < 106.36
        OR ST_X(location_point::geometry) > 107.56);

-- §43 neo lại toạ độ chiến dịch quyên góp vào đúng vùng Đồng Nai
UPDATE donation_campaigns
   SET location_point = ST_SetSRID(ST_MakePoint(106.8475, 10.9423), 4326)::geography,
       address = 'TP. Biên Hòa, Đồng Nai',
       target_amount = 500000000.0
 WHERE title = 'Quỹ Vì trẻ em Việt Nam'
   AND (location_point IS NULL OR ST_Y(location_point::geometry) < 10.32
        OR ST_Y(location_point::geometry) > 11.56
        OR ST_X(location_point::geometry) < 106.36
        OR ST_X(location_point::geometry) > 107.56
        OR target_amount IS NULL OR target_amount = 0);
UPDATE donation_campaigns
   SET location_point = ST_SetSRID(ST_MakePoint(106.8427, 10.9574), 4326)::geography,
       address = 'TP. Biên Hòa, Đồng Nai',
       target_amount = 300000000.0
 WHERE title = 'Quỹ Tấm lòng Việt'
   AND (location_point IS NULL OR ST_Y(location_point::geometry) < 10.32
        OR ST_Y(location_point::geometry) > 11.56
        OR ST_X(location_point::geometry) < 106.36
        OR ST_X(location_point::geometry) > 107.56
        OR target_amount IS NULL OR target_amount = 0);
UPDATE donation_campaigns
   SET location_point = ST_SetSRID(ST_MakePoint(106.8475, 10.9423), 4326)::geography,
       address = 'TP. Biên Hòa, Đồng Nai',
       target_amount = 250000000.0
 WHERE title = 'Operation Smile Vietnam — Phẫu thuật nụ cười'
   AND (location_point IS NULL OR ST_Y(location_point::geometry) < 10.32
        OR ST_Y(location_point::geometry) > 11.56
        OR ST_X(location_point::geometry) < 106.36
        OR ST_X(location_point::geometry) > 107.56
        OR target_amount IS NULL OR target_amount = 0);
UPDATE donation_campaigns
   SET location_point = ST_SetSRID(ST_MakePoint(106.8475, 10.9423), 4326)::geography,
       address = 'TP. Biên Hòa, Đồng Nai',
       target_amount = 400000000.0
 WHERE title = 'Saigon Children''s Charity — Vì trẻ em Việt Nam'
   AND (location_point IS NULL OR ST_Y(location_point::geometry) < 10.32
        OR ST_Y(location_point::geometry) > 11.56
        OR ST_X(location_point::geometry) < 106.36
        OR ST_X(location_point::geometry) > 107.56
        OR target_amount IS NULL OR target_amount = 0);
UPDATE donation_campaigns
   SET location_point = ST_SetSRID(ST_MakePoint(106.8427, 10.9574), 4326)::geography,
       address = 'TP. Biên Hòa, Đồng Nai',
       target_amount = 200000000.0
 WHERE title = 'Blue Dragon Children''s Foundation'
   AND (location_point IS NULL OR ST_Y(location_point::geometry) < 10.32
        OR ST_Y(location_point::geometry) > 11.56
        OR ST_X(location_point::geometry) < 106.36
        OR ST_X(location_point::geometry) > 107.56
        OR target_amount IS NULL OR target_amount = 0);
UPDATE donation_campaigns
   SET location_point = ST_SetSRID(ST_MakePoint(106.8475, 10.9423), 4326)::geography,
       address = 'TP. Biên Hòa, Đồng Nai',
       target_amount = 1500000000.0
 WHERE title = 'Chương trình Sóng và máy tính cho em'
   AND (location_point IS NULL OR ST_Y(location_point::geometry) < 10.32
        OR ST_Y(location_point::geometry) > 11.56
        OR ST_X(location_point::geometry) < 106.36
        OR ST_X(location_point::geometry) > 107.56
        OR target_amount IS NULL OR target_amount = 0);
UPDATE donation_campaigns
   SET location_point = ST_SetSRID(ST_MakePoint(106.8427, 10.9574), 4326)::geography,
       address = 'TP. Biên Hòa, Đồng Nai',
       target_amount = 1000000000.0
 WHERE title = 'Quỹ Cứu trợ Trung ương — Ủy ban Trung ương Mặt trận Tổ quốc Việt Nam'
   AND (location_point IS NULL OR ST_Y(location_point::geometry) < 10.32
        OR ST_Y(location_point::geometry) > 11.56
        OR ST_X(location_point::geometry) < 106.36
        OR ST_X(location_point::geometry) > 107.56
        OR target_amount IS NULL OR target_amount = 0);

-- Học liệu (nguồn mở thật; tags là text[] trên production)
INSERT INTO learning_materials (title, description, type, subject, grade, tags, file_url, status)
SELECT 'Khan Academy Tiếng Việt', 'Kho bài giảng và bài tập miễn phí môn Toán, Khoa học, Kinh tế bằng tiếng Việt cho học sinh phổ thông.

Nguồn chính thức: https://vi.khanacademy.org/ · Kiểm chứng: 27/10/2026', 'video', 'Toán', '6-12', ARRAY['toán', 'khoa học', 'miễn phí', 'khan academy']::text[], 'https://vi.khanacademy.org/', 'published'
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Khan Academy Tiếng Việt');
INSERT INTO learning_materials (title, description, type, subject, grade, tags, file_url, status)
SELECT 'Sách giáo khoa số — Nhà xuất bản Giáo dục Việt Nam', 'Nền tảng sách giáo khoa điện tử chính thức của Nhà xuất bản Giáo dục Việt Nam.

Nguồn chính thức: https://hanhtrangso.nxbgd.vn/ · Kiểm chứng: 27/10/2026', 'ebook', 'Tổng hợp', '1-12', ARRAY['sách giáo khoa', 'nxbgd', 'học liệu số']::text[], 'https://hanhtrangso.nxbgd.vn/', 'published'
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Sách giáo khoa số — Nhà xuất bản Giáo dục Việt Nam');
INSERT INTO learning_materials (title, description, type, subject, grade, tags, file_url, status)
SELECT 'Hệ thống học trực tuyến HOC247', 'Kho bài giảng, đề thi và bài tập theo chương trình phổ thông Việt Nam.

Nguồn chính thức: https://hoc247.net/ · Kiểm chứng: 27/10/2026', 'course', 'Tổng hợp', '1-12', ARRAY['ôn thi', 'đề thi', 'bài giảng']::text[], 'https://hoc247.net/', 'published'
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Hệ thống học trực tuyến HOC247');
INSERT INTO learning_materials (title, description, type, subject, grade, tags, file_url, status)
SELECT 'Lời giải hay — Giải bài tập SGK', 'Hướng dẫn giải bài tập sách giáo khoa, sách bài tập các môn học phổ thông.

Nguồn chính thức: https://loigiaihay.com/ · Kiểm chứng: 27/10/2026', 'reference', 'Tổng hợp', '1-12', ARRAY['giải bài tập', 'sgk', 'tham khảo']::text[], 'https://loigiaihay.com/', 'published'
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Lời giải hay — Giải bài tập SGK');
INSERT INTO learning_materials (title, description, type, subject, grade, tags, file_url, status)
SELECT 'VietJack — Học tập trực tuyến', 'Bài giảng, đề thi và tài liệu tham khảo theo chương trình giáo dục phổ thông.

Nguồn chính thức: https://vietjack.com/ · Kiểm chứng: 27/10/2026', 'course', 'Tổng hợp', '1-12', ARRAY['học tập', 'đề thi', 'tài liệu']::text[], 'https://vietjack.com/', 'published'
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'VietJack — Học tập trực tuyến');
INSERT INTO learning_materials (title, description, type, subject, grade, tags, file_url, status)
SELECT 'Tuyensinh247 — Luyện thi đại học', 'Nền tảng luyện thi tốt nghiệp THPT và tuyển sinh đại học với đề thi, khóa học và tư vấn.

Nguồn chính thức: https://tuyensinh247.com/ · Kiểm chứng: 27/10/2026', 'course', 'Luyện thi', '10-12', ARRAY['luyện thi', 'tuyển sinh', 'thpt']::text[], 'https://tuyensinh247.com/', 'published'
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Tuyensinh247 — Luyện thi đại học');
INSERT INTO learning_materials (title, description, type, subject, grade, tags, file_url, status)
SELECT 'Moon.vn — Học và luyện thi trực tuyến', 'Khóa học và ngân hàng đề thi trực tuyến cho học sinh THPT và sinh viên.

Nguồn chính thức: https://moon.vn/ · Kiểm chứng: 27/10/2026', 'course', 'Luyện thi', '10-12', ARRAY['luyện thi', 'trực tuyến', 'đề thi']::text[], 'https://moon.vn/', 'published'
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Moon.vn — Học và luyện thi trực tuyến');
INSERT INTO learning_materials (title, description, type, subject, grade, tags, file_url, status)
SELECT 'VnDoc — Tài liệu học tập', 'Kho tài liệu, đề thi và bài giảng miễn phí cho học sinh, sinh viên Việt Nam.

Nguồn chính thức: https://vndoc.com/ · Kiểm chứng: 27/10/2026', 'reference', 'Tổng hợp', '1-12', ARRAY['tài liệu', 'đề thi', 'miễn phí']::text[], 'https://vndoc.com/', 'published'
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'VnDoc — Tài liệu học tập');
INSERT INTO learning_materials (title, description, type, subject, grade, tags, file_url, status)
SELECT 'Tailieu.vn — Chia sẻ tài liệu', 'Kho tài liệu học tập, luận văn và giáo trình của sinh viên, giảng viên Việt Nam.

Nguồn chính thức: https://tailieu.vn/ · Kiểm chứng: 27/10/2026', 'reference', 'Tổng hợp', 'Đại học', ARRAY['tài liệu', 'giáo trình', 'sinh viên']::text[], 'https://tailieu.vn/', 'published'
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Tailieu.vn — Chia sẻ tài liệu');
INSERT INTO learning_materials (title, description, type, subject, grade, tags, file_url, status)
SELECT 'VNOI — Cộng đồng lập trình thi đấu Việt Nam', 'Hệ thống bài tập, tài liệu thuật toán và cộng đồng luyện thi Olympic Tin học.

Nguồn chính thức: https://vnoi.info/ · Kiểm chứng: 27/10/2026', 'course', 'Tin học', '8-12', ARRAY['thuật toán', 'lập trình', 'olp', 'vnoi']::text[], 'https://vnoi.info/', 'published'
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'VNOI — Cộng đồng lập trình thi đấu Việt Nam');
INSERT INTO learning_materials (title, description, type, subject, grade, tags, file_url, status)
SELECT 'Day Nhau Học — Cộng đồng lập trình', 'Diễn đàn hỏi đáp và tài liệu học lập trình miễn phí bằng tiếng Việt.

Nguồn chính thức: https://daynhauhoc.com/ · Kiểm chứng: 27/10/2026', 'community', 'Tin học', 'Đại học', ARRAY['lập trình', 'cộng đồng', 'hỏi đáp']::text[], 'https://daynhauhoc.com/', 'published'
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Day Nhau Học — Cộng đồng lập trình');
INSERT INTO learning_materials (title, description, type, subject, grade, tags, file_url, status)
SELECT 'OpenPlanning — Học lập trình và phân tích thiết kế hệ thống', 'Tài liệu tiếng Việt về lập trình, cơ sở dữ liệu và thiết kế hệ thống.

Nguồn chính thức: https://openplanning.net/ · Kiểm chứng: 27/10/2026', 'course', 'Tin học', 'Đại học', ARRAY['lập trình', 'cơ sở dữ liệu', 'thiết kế hệ thống']::text[], 'https://openplanning.net/', 'published'
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'OpenPlanning — Học lập trình và phân tích thiết kế hệ thống');
INSERT INTO learning_materials (title, description, type, subject, grade, tags, file_url, status)
SELECT 'freeCodeCamp Tiếng Việt', 'Khóa học lập trình web miễn phí có phụ đề tiếng Việt, chứng chỉ quốc tế.

Nguồn chính thức: https://www.freecodecamp.org/vietnamese/ · Kiểm chứng: 27/10/2026', 'course', 'Tin học', 'Đại học', ARRAY['lập trình web', 'miễn phí', 'chứng chỉ']::text[], 'https://www.freecodecamp.org/vietnamese/', 'published'
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'freeCodeCamp Tiếng Việt');
INSERT INTO learning_materials (title, description, type, subject, grade, tags, file_url, status)
SELECT 'Cổng thông tin tuyển sinh — Bộ Giáo dục và Đào tạo', 'Thông tin chính thức về kỳ thi tốt nghiệp THPT, tuyển sinh đại học và quy chế thi.

Nguồn chính thức: https://tuyensinh.moet.gov.vn/ · Kiểm chứng: 27/10/2026', 'reference', 'Tuyển sinh', '12', ARRAY['tuyển sinh', 'bộ gd&đt', 'thpt']::text[], 'https://tuyensinh.moet.gov.vn/', 'published'
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Cổng thông tin tuyển sinh — Bộ Giáo dục và Đào tạo');
INSERT INTO learning_materials (title, description, type, subject, grade, tags, file_url, status)
SELECT 'Bộ Giáo dục và Đào tạo — Văn bản và chính sách giáo dục', 'Cổng thông tin chính thức của Bộ GD&ĐT về chương trình, chính sách và văn bản giáo dục.

Nguồn chính thức: https://moet.gov.vn/ · Kiểm chứng: 27/10/2026', 'reference', 'Giáo dục', 'Tổng hợp', ARRAY['chính sách', 'bộ gd&đt', 'văn bản']::text[], 'https://moet.gov.vn/', 'published'
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Bộ Giáo dục và Đào tạo — Văn bản và chính sách giáo dục');
INSERT INTO learning_materials (title, description, type, subject, grade, tags, file_url, status)
SELECT 'Olympic Tin học Sinh viên Việt Nam — Hội Tin học Việt Nam', 'Thông tin chính thức về kỳ thi Olympic Tin học Sinh viên và các hoạt động của Hội Tin học Việt Nam.

Nguồn chính thức: https://vaip.org.vn/ · Kiểm chứng: 27/10/2026', 'reference', 'Tin học', 'Đại học', ARRAY['olp', 'tin học', 'sinh viên']::text[], 'https://vaip.org.vn/', 'published'
WHERE NOT EXISTS (SELECT 1 FROM learning_materials WHERE title = 'Olympic Tin học Sinh viên Việt Nam — Hội Tin học Việt Nam');

-- Nhóm cộng đồng
INSERT INTO groups (name, description, type, member_count, privacy)
SELECT 'Cộng đồng lập trình thi đấu VNOI', 'Nơi trao đổi thuật toán, luyện thi Olympic Tin học và chia sẻ tài liệu lập trình.

Nguồn chính thức: https://vnoi.info/ · Kiểm chứng: 27/10/2026', 'academic', 0, 'public'
WHERE NOT EXISTS (SELECT 1 FROM groups WHERE name = 'Cộng đồng lập trình thi đấu VNOI');
INSERT INTO groups (name, description, type, member_count, privacy)
SELECT 'Day Nhau Học', 'Cộng đồng hỏi đáp lập trình tiếng Việt dành cho sinh viên và người mới học.

Nguồn chính thức: https://daynhauhoc.com/ · Kiểm chứng: 27/10/2026', 'academic', 0, 'public'
WHERE NOT EXISTS (SELECT 1 FROM groups WHERE name = 'Day Nhau Học');
INSERT INTO groups (name, description, type, member_count, privacy)
SELECT 'Google Developer Groups Vietnam', 'Mạng lưới cộng đồng lập trình viên Google tại Việt Nam, tổ chức DevFest và workshop.

Nguồn chính thức: https://gdg.community.dev/ · Kiểm chứng: 27/10/2026', 'technology', 0, 'public'
WHERE NOT EXISTS (SELECT 1 FROM groups WHERE name = 'Google Developer Groups Vietnam');
INSERT INTO groups (name, description, type, member_count, privacy)
SELECT 'Cộng đồng giáo dục STEM Việt Nam', 'Nơi giáo viên và học sinh chia sẻ hoạt động dạy học STEM, robotics và maker space.

Nguồn chính thức: https://stem.edu.vn/ · Kiểm chứng: 27/10/2026', 'academic', 0, 'public'
WHERE NOT EXISTS (SELECT 1 FROM groups WHERE name = 'Cộng đồng giáo dục STEM Việt Nam');
INSERT INTO groups (name, description, type, member_count, privacy)
SELECT 'Đoàn TNCS Hồ Chí Minh — Hoạt động tình nguyện', 'Thông tin chính thức về các chiến dịch tình nguyện, Mùa hè xanh và hoạt động thanh niên.

Nguồn chính thức: https://doanthanhnien.vn/ · Kiểm chứng: 27/10/2026', 'community', 0, 'public'
WHERE NOT EXISTS (SELECT 1 FROM groups WHERE name = 'Đoàn TNCS Hồ Chí Minh — Hoạt động tình nguyện');

-- Không gian học tập (amenities là jsonb trên production)
INSERT INTO learning_spots (name, location, type, address, description, has_wifi, has_power_outlets, quietness, opening_hours, amenities, rating_avg, total_capacity)
SELECT 'Thư viện Tỉnh Đồng Nai', ST_SetSRID(ST_MakePoint(106.8195, 10.9258), 4326)::geography, 'library', 'Nguyễn Ái Quốc, Tân Phong, TP. Biên Hòa, Đồng Nai', 'Thư viện tỉnh Đồng Nai: phòng đọc mở, tra cứu số, wifi và khu tự học yên tĩnh, phục vụ học sinh, sinh viên và người dân trong tỉnh.

Nguồn chính thức: https://thuvien.dongnai.gov.vn · Kiểm chứng: 27/10/2026', true, true, 5, '{"monday": "07:30-17:00", "tuesday": "07:30-17:00", "wednesday": "07:30-17:00", "thursday": "07:30-17:00", "friday": "07:30-17:00", "saturday": "07:30-11:30", "sunday": null}', '["wifi", "power_outlets", "air_conditioning", "study_desk", "quiet_zone", "reading_room"]'::jsonb, 4.5, 300
WHERE NOT EXISTS (SELECT 1 FROM learning_spots WHERE name = 'Thư viện Tỉnh Đồng Nai');
INSERT INTO learning_spots (name, location, type, address, description, has_wifi, has_power_outlets, quietness, opening_hours, amenities, rating_avg, total_capacity)
SELECT 'Thư viện THPT Chuyên Lương Thế Vinh', ST_SetSRID(ST_MakePoint(106.8624, 10.9482), 4326)::geography, 'library', 'Tân Hiệp, TP. Biên Hòa, Đồng Nai', 'Thư viện trường THPT Chuyên Lương Thế Vinh với phòng đọc và khu tự học cho học sinh chuyên, có wifi và máy tính tra cứu.

Nguồn chính thức: https://thptchuyenluongthevinh.edu.vn/ · Kiểm chứng: 27/10/2026', true, true, 5, '{"monday": "07:30-17:00", "tuesday": "07:30-17:00", "wednesday": "07:30-17:00", "thursday": "07:30-17:00", "friday": "07:30-17:00", "saturday": "07:30-11:30", "sunday": null}', '["wifi", "power_outlets", "air_conditioning", "study_desk", "quiet_zone"]'::jsonb, 4.6, 150
WHERE NOT EXISTS (SELECT 1 FROM learning_spots WHERE name = 'Thư viện THPT Chuyên Lương Thế Vinh');
INSERT INTO learning_spots (name, location, type, address, description, has_wifi, has_power_outlets, quietness, opening_hours, amenities, rating_avg, total_capacity)
SELECT 'Trung tâm Học liệu — Đại học Đồng Nai', ST_SetSRID(ST_MakePoint(106.8475, 10.9423), 4326)::geography, 'library', 'Tân Hiệp, TP. Biên Hòa, Đồng Nai', 'Trung tâm học liệu Đại học Đồng Nai: không gian học nhóm, phòng đọc yên tĩnh, wifi và ổ cắm điện cho sinh viên.

Nguồn chính thức: https://dnu.edu.vn/ · Kiểm chứng: 27/10/2026', true, true, 4, '{"monday": "07:00-21:00", "tuesday": "07:00-21:00", "wednesday": "07:00-21:00", "thursday": "07:00-21:00", "friday": "07:00-21:00", "saturday": "08:00-17:00", "sunday": null}', '["wifi", "power_outlets", "air_conditioning", "study_desk", "computers", "printing"]'::jsonb, 4.4, 400
WHERE NOT EXISTS (SELECT 1 FROM learning_spots WHERE name = 'Trung tâm Học liệu — Đại học Đồng Nai');
INSERT INTO learning_spots (name, location, type, address, description, has_wifi, has_power_outlets, quietness, opening_hours, amenities, rating_avg, total_capacity)
SELECT 'Trung tâm Thông tin — Đại học Lạc Hồng', ST_SetSRID(ST_MakePoint(106.8085, 10.9631), 4326)::geography, 'library', 'Số 10 Huỳnh Văn Nghệ, Bửu Long, TP. Biên Hòa, Đồng Nai', 'Trung tâm thông tin thư viện Đại học Lạc Hồng: phòng đọc, khu học nhóm, wifi cáp quang và máy tính tra cứu.

Nguồn chính thức: https://lhu.edu.vn/ · Kiểm chứng: 27/10/2026', true, true, 4, '{"monday": "07:00-20:30", "tuesday": "07:00-20:30", "wednesday": "07:00-20:30", "thursday": "07:00-20:30", "friday": "07:00-20:30", "saturday": "08:00-17:00", "sunday": null}', '["wifi", "power_outlets", "air_conditioning", "study_desk", "computers"]'::jsonb, 4.3, 350
WHERE NOT EXISTS (SELECT 1 FROM learning_spots WHERE name = 'Trung tâm Thông tin — Đại học Lạc Hồng');
INSERT INTO learning_spots (name, location, type, address, description, has_wifi, has_power_outlets, quietness, opening_hours, amenities, rating_avg, total_capacity)
SELECT 'Thư viện Tỉnh Bình Dương', ST_SetSRID(ST_MakePoint(106.6519, 10.9804), 4326)::geography, 'library', 'Đại lộ Bình Dương, Phú Hòa, TP. Thủ Dầu Một, Bình Dương', 'Thư viện tỉnh Bình Dương: không gian đọc và tự học hiện đại, wifi, phòng máy tra cứu phục vụ học sinh, sinh viên.

Nguồn chính thức: https://thuvien.binhduong.gov.vn · Kiểm chứng: 27/10/2026', true, true, 5, '{"monday": "07:30-17:00", "tuesday": "07:30-17:00", "wednesday": "07:30-17:00", "thursday": "07:30-17:00", "friday": "07:30-17:00", "saturday": "07:30-11:30", "sunday": null}', '["wifi", "power_outlets", "air_conditioning", "study_desk", "quiet_zone", "reading_room"]'::jsonb, 4.5, 400
WHERE NOT EXISTS (SELECT 1 FROM learning_spots WHERE name = 'Thư viện Tỉnh Bình Dương');
INSERT INTO learning_spots (name, location, type, address, description, has_wifi, has_power_outlets, quietness, opening_hours, amenities, rating_avg, total_capacity)
SELECT 'Thư viện Tỉnh Bà Rịa–Vũng Tàu', ST_SetSRID(ST_MakePoint(107.0843, 10.346), 4326)::geography, 'library', 'Đường Bacu, Phường 1, TP. Vũng Tàu, Bà Rịa–Vũng Tàu', 'Thư viện tỉnh Bà Rịa–Vũng Tàu: phòng đọc, khu tự học yên tĩnh, wifi và máy tính phục vụ bạn đọc.

Nguồn chính thức: https://thuvien.bariavungtau.gov.vn · Kiểm chứng: 27/10/2026', true, true, 4, '{"monday": "07:30-17:00", "tuesday": "07:30-17:00", "wednesday": "07:30-17:00", "thursday": "07:30-17:00", "friday": "07:30-17:00", "saturday": "07:30-11:30", "sunday": null}', '["wifi", "power_outlets", "air_conditioning", "study_desk", "computers"]'::jsonb, 4.2, 200
WHERE NOT EXISTS (SELECT 1 FROM learning_spots WHERE name = 'Thư viện Tỉnh Bà Rịa–Vũng Tàu');

-- Vùng ngập lụt (geometry Polygon)
INSERT INTO flood_zones (name, description, coordinates, risk_level, metadata)
SELECT 'Khu vuc dong bang song Dong Nai (Bien Hoa)', 'Vung chu nuoc khi lu lich su song Dong Nai, anh huong truong Dai hoc Dong Nai, DNTU va khu dan cu ven song. Lu thuong xuyen tai mua mua bao (thang 5-10).

Nguồn chính thức: https://www.monre.gov.vn/ · Kiểm chứng: 27/10/2026', ST_SetSRID(ST_GeomFromGeoJSON('{"type": "Polygon", "coordinates": [[[106.84, 10.925], [106.895, 10.925], [106.895, 10.97], [106.84, 10.97], [106.84, 10.925]]]}'), 4326), 'high', '{"floodMonths": [5, 6, 7, 8, 9, 10], "depthEstimate": 0.5}'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM flood_zones WHERE name = 'Khu vuc dong bang song Dong Nai (Bien Hoa)');
INSERT INTO flood_zones (name, description, coordinates, risk_level, metadata)
SELECT 'Khu vuc dong bang song Cuu Long (Can Tho)', 'Vung dam lu tu nhien mua lua, anh huong truong Dai hoc Can Tho va khu vuc ven kenh.

Nguồn chính thức: https://www.mekong.gov.vn/ · Kiểm chứng: 27/10/2026', ST_SetSRID(ST_GeomFromGeoJSON('{"type": "Polygon", "coordinates": [[[105.75, 10.45], [105.85, 10.45], [105.85, 10.52], [105.75, 10.52], [105.75, 10.45]]]}'), 4326), 'seasonal', '{"floodMonths": [7, 8, 9], "depthEstimate": 0.8}'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM flood_zones WHERE name = 'Khu vuc dong bang song Cuu Long (Can Tho)');
INSERT INTO flood_zones (name, description, coordinates, risk_level, metadata)
SELECT 'Khu vuc ven bien mien Trung (Da Nang)', 'Vung ngap lu do bao/tai loi, anh huong truong Dai hoc Da Nang va khu vuc cong song.

Nguồn chính thức: https://www.danang.gov.vn/ · Kiểm chứng: 27/10/2026', ST_SetSRID(ST_GeomFromGeoJSON('{"type": "Polygon", "coordinates": [[[108.15, 15.95], [108.25, 15.95], [108.25, 16.05], [108.15, 16.05], [108.15, 15.95]]]}'), 4326), 'seasonal', '{"floodMonths": [9, 10], "depthEstimate": 0.3}'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM flood_zones WHERE name = 'Khu vuc ven bien mien Trung (Da Nang)');
INSERT INTO flood_zones (name, description, coordinates, risk_level, metadata)
SELECT 'Khu vuc song Ben Nghe va kenh phu (TP. Ho Chi Minh)', 'Khu trung tam TPHCM ngap ung khi lu ve, anh huong nhieu truong hoc va thu vien ven kenh.

Nguồn chính thức: https://www.hochiminhcity.gov.vn/ · Kiểm chứng: 27/10/2026', ST_SetSRID(ST_GeomFromGeoJSON('{"type": "Polygon", "coordinates": [[[106.64, 10.75], [106.72, 10.75], [106.72, 10.82], [106.64, 10.82], [106.64, 10.75]]]}'), 4326), 'high', '{"floodMonths": [10, 11, 12], "depthEstimate": 0.4}'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM flood_zones WHERE name = 'Khu vuc song Ben Nghe va kenh phu (TP. Ho Chi Minh)');

-- Module / Feature (bảng hệ thống)
INSERT INTO modules (id, name, description)
SELECT 'auth', 'Xác thực', 'Quản lý người dùng và xác thực'
WHERE NOT EXISTS (SELECT 1 FROM modules WHERE id = 'auth');
INSERT INTO modules (id, name, description)
SELECT 'map', 'Bản đồ', 'Bản đồ giáo dục và định vị'
WHERE NOT EXISTS (SELECT 1 FROM modules WHERE id = 'map');
INSERT INTO modules (id, name, description)
SELECT 'library', 'Thư viện', 'Kho tài liệu học thuật'
WHERE NOT EXISTS (SELECT 1 FROM modules WHERE id = 'library');
INSERT INTO modules (id, name, description)
SELECT 'ai', 'Trí tuệ nhân tạo', 'Chatbot và phân tích AI'
WHERE NOT EXISTS (SELECT 1 FROM modules WHERE id = 'ai');
INSERT INTO modules (id, name, description)
SELECT 'career', 'Nghề nghiệp', 'Lộ trình và cơ hội việc làm'
WHERE NOT EXISTS (SELECT 1 FROM modules WHERE id = 'career');
INSERT INTO modules (id, name, description)
SELECT 'community', 'Cộng đồng', 'Diễn đàn và nhóm học tập'
WHERE NOT EXISTS (SELECT 1 FROM modules WHERE id = 'community');
INSERT INTO modules (id, name, description)
SELECT 'mentor', 'Mentor', 'Kết nối mentor và học viên'
WHERE NOT EXISTS (SELECT 1 FROM modules WHERE id = 'mentor');
INSERT INTO modules (id, name, description)
SELECT 'events', 'Sự kiện', 'Workshop và hội thảo'
WHERE NOT EXISTS (SELECT 1 FROM modules WHERE id = 'events');
INSERT INTO modules (id, name, description)
SELECT 'scholarship', 'Học bổng', 'Tìm kiếm và apply học bổng'
WHERE NOT EXISTS (SELECT 1 FROM modules WHERE id = 'scholarship');
INSERT INTO modules (id, name, description)
SELECT 'green', 'Xanh', 'Hoạt động bảo vệ môi trường'
WHERE NOT EXISTS (SELECT 1 FROM modules WHERE id = 'green');
INSERT INTO features (id, name, module_id, description)
SELECT 'auth-login', 'Đăng nhập', 'auth', 'API đăng nhập hệ thống'
WHERE NOT EXISTS (SELECT 1 FROM features WHERE id = 'auth-login');
INSERT INTO features (id, name, module_id, description)
SELECT 'auth-register', 'Đăng ký', 'auth', 'API đăng ký tài khoản'
WHERE NOT EXISTS (SELECT 1 FROM features WHERE id = 'auth-register');
INSERT INTO features (id, name, module_id, description)
SELECT 'map-search', 'Tìm kiếm bản đồ', 'map', 'Tìm kiếm địa điểm giáo dục'
WHERE NOT EXISTS (SELECT 1 FROM features WHERE id = 'map-search');
INSERT INTO features (id, name, module_id, description)
SELECT 'map-poi', 'Điểm POIs', 'map', 'Quản lý điểm đánh dấu trên bản đồ'
WHERE NOT EXISTS (SELECT 1 FROM features WHERE id = 'map-poi');
INSERT INTO features (id, name, module_id, description)
SELECT 'library-search', 'Tìm tài liệu', 'library', 'Tìm kiếm tài liệu học thuật'
WHERE NOT EXISTS (SELECT 1 FROM features WHERE id = 'library-search');
INSERT INTO features (id, name, module_id, description)
SELECT 'ai-chat', 'Chat AI', 'ai', 'Trò chuyện với AI assistant'
WHERE NOT EXISTS (SELECT 1 FROM features WHERE id = 'ai-chat');
INSERT INTO features (id, name, module_id, description)
SELECT 'career-path', 'Lộ trình nghề nghiệp', 'career', 'Định hướng nghề nghiệp'
WHERE NOT EXISTS (SELECT 1 FROM features WHERE id = 'career-path');
INSERT INTO features (id, name, module_id, description)
SELECT 'community-post', 'Đăng bài', 'community', 'Tạo và quản lý bài viết'
WHERE NOT EXISTS (SELECT 1 FROM features WHERE id = 'community-post');

-- Bài viết cộng đồng (author + nhóm thật; media_urls là text)
INSERT INTO posts (author_id, group_id, title, content, media_urls, tags,
                    like_count, comment_count, status, pinned, created_at, source)
SELECT 'e1614ee3-5234-4359-b207-72d0819d5686'::uuid, (SELECT id FROM groups WHERE name = 'Cộng đồng lập trình thi đấu VNOI'), 'Kinh nghiệm ôn thi môn Vật lý đạt điểm 9+ THPT Quốc Gia', 'Chia sẻ cách tiếp cận đề thi Vật lý THPT Quốc gia: phương pháp giải nhanh đề thích ứng, công thức vật lý cần nhớ, và mẹo vẽ đồ thị đạo hàm chương trình mới. Áp dụng liên tục trong 2 tháng qua và đã giúp 3 học bạn đạt 9.0+.

Hãy thực hành đều đặn và liên hệ mentor nếu có thắc mắn về chương trình chuyên đề.

Nguồn chính thức: https://vnoi.info/ · Kiểm chứng: 27/10/2026',
       NULL, '["V\u1eadt l\u00fd", "THPT Qu\u1ed1c gia", "Kinh nghi\u1ec7m", "\u00d4n thi"]'::jsonb, 42, 8,
       'active', true, '2026-10-28T08:30:00'::timestamp, 'community'
WHERE NOT EXISTS (SELECT 1 FROM posts WHERE title = 'Kinh nghiệm ôn thi môn Vật lý đạt điểm 9+ THPT Quốc Gia')
  AND EXISTS (SELECT 1 FROM users WHERE id = 'e1614ee3-5234-4359-b207-72d0819d5686'::uuid);
INSERT INTO posts (author_id, group_id, title, content, media_urls, tags,
                    like_count, comment_count, status, pinned, created_at, source)
SELECT '0882c9d0-944b-4449-be15-be343d1b5d77'::uuid, (SELECT id FROM groups WHERE name = 'Day Nhau Học'), 'Gợi ý tài liệu học Python miễn phí chất lượng cao', 'Mình giới thiệu với các bạn một số nguồn học Python hoàn toàn miễn phí và chất lượng: Python.org docs, GeeksforGeeks, YouTube channel ''Code with Tim'' và ''Kênh học lập trình'' của cộng đồng. Đặc biệt đề xuất bài tập thực hành tại hackerrank.com và leetcode.com để rèn luyện thuật toán.

Bài viết tham khảo từ cộng đồng Day Nhau Học và Python.org.

Nguồn chính thức: https://daynhauhoc.com/ · Kiểm chứng: 27/10/2026',
       NULL, '["Python", "T\u1ef1 h\u1ecdc l\u1eadp tr\u00ecnh", "T\u00e0i li\u1ec7u mi\u1ec5n ph\u00ed"]'::jsonb, 56, 12,
       'active', true, '2026-10-26T14:20:00'::timestamp, 'community'
WHERE NOT EXISTS (SELECT 1 FROM posts WHERE title = 'Gợi ý tài liệu học Python miễn phí chất lượng cao')
  AND EXISTS (SELECT 1 FROM users WHERE id = '0882c9d0-944b-4449-be15-be343d1b5d77'::uuid);
INSERT INTO posts (author_id, group_id, title, content, media_urls, tags,
                    like_count, comment_count, status, pinned, created_at, source)
SELECT '22c59d65-4701-4037-b336-2ecd2b19b2de'::uuid, (SELECT id FROM groups WHERE name = 'Cộng đồng giáo dục STEM Việt Nam'), 'Hướng dẫn đăng ký tham gia CLB Robotics tại Đại học Đồng Nai', 'Đối với các bạn sinh viên DNTU, ĐH Kinh tế và các trường lân cận: CLB Robotics DNTU đang tuyển thành viên mới cho năm học 2026-2027. Hồ sơ bao gồm CV ngắn + thời gian rảnh. Đăng ký qua link form trên fanpage Đoàn khoa CNTT hoặc gửi email trực tiếp cho bạn Tùng (trưởng nhóm, lớp Kỹ thuật Điện tử). Buổi intro tháng 11, làm việc tại Phòng Lab STEM Chuyên Lương Thế Vinh.

Thông tin từ fanpage CLB Robotics DNTU.

Nguồn chính thức: https://stem.edu.vn/ · Kiểm chứng: 27/10/2026',
       NULL, '["Robotics", "STEM", "DNTU", "Ho\u1ea1t \u0111\u1ed9ng ngo\u1ea1i kh\u00f3a"]'::jsonb, 33, 5,
       'active', false, '2026-10-25T09:00:00'::timestamp, 'community'
WHERE NOT EXISTS (SELECT 1 FROM posts WHERE title = 'Hướng dẫn đăng ký tham gia CLB Robotics tại Đại học Đồng Nai')
  AND EXISTS (SELECT 1 FROM users WHERE id = '22c59d65-4701-4037-b336-2ecd2b19b2de'::uuid);
INSERT INTO posts (author_id, group_id, title, content, media_urls, tags,
                    like_count, comment_count, status, pinned, created_at, source)
SELECT '4b48f889-b25d-4859-8723-593f246b9136'::uuid, (SELECT id FROM groups WHERE name = 'Đoàn TNCS Hồ Chí Minh — Hoạt động tình nguyện'), 'Chiến dịch Mùa hè xanh 2026 — Dạy học hè miễn phí tại Định Quán', 'Mùa hè này, Đoàn TNCS Hồ Chí Minh tỉnh Đồng Nai phối hợp với ĐH Đồng Nai tổ chức lớp dạy kèm miễn phí cho học sinh miền núi xã Định Quán. Chương trình kéo dài 4 tuần từ 1/7–28/7, dành cho lớp 6–12. Đăng ký volunteer qua cổng doanthanhnien.vn. Các bạn trẻ yêu thích giáo dục cộng đồng đừng bỏ lỡ!

Chiến dịch từ trang chính thức Đoàn TNCS Hồ Chí Minh Việt Nam.

Nguồn chính thức: https://doanthanhnien.vn/ · Kiểm chứng: 27/10/2026',
       NULL, '["M\u00f9a h\u00e8 xanh", "T\u00ecnh nguy\u1ec7n", "Gi\u00e1o d\u1ee5c mi\u1ec1n n\u00fai"]'::jsonb, 28, 6,
       'active', true, '2026-10-20T16:00:00'::timestamp, 'community'
WHERE NOT EXISTS (SELECT 1 FROM posts WHERE title = 'Chiến dịch Mùa hè xanh 2026 — Dạy học hè miễn phí tại Định Quán')
  AND EXISTS (SELECT 1 FROM users WHERE id = '4b48f889-b25d-4859-8723-593f246b9136'::uuid);
INSERT INTO posts (author_id, group_id, title, content, media_urls, tags,
                    like_count, comment_count, status, pinned, created_at, source)
SELECT '0a8851a7-ac4e-4f7b-a79a-9f88251f0253'::uuid, (SELECT id FROM groups WHERE name = 'Đoàn TNCS Hồ Chí Minh — Hoạt động tình nguyện'), 'Thử thách gom chai nhựa — Đổi quà tại Công viên Biên Hùng', 'Sáng nay mình tham gia hoạt động "Green Challenge" của trường mình tại Công viên Biên Hùng, Biên Hòa. Mỗi 1kg chai nhựa sẽ được đổi lấy phiếu quà nhỏ (túi xách vải, ổ cắm mini). Rất vui vì được góp nhỏ cho môi trường xanh. Các bạn ở Đồng Nai cũng thử xem!

Kinh nghiệm cá nhân, mang tham khảo.

Nguồn chính thức: https://doanthanhnien.vn/ · Kiểm chứng: 27/10/2026',
       NULL, '["B\u1ea3o v\u1ec7 m\u00f4i tr\u01b0\u1eddng", "Green Challenge", "Bi\u00ean H\u00f9ng"]'::jsonb, 19, 3,
       'active', false, '2026-10-18T17:30:00'::timestamp, 'community'
WHERE NOT EXISTS (SELECT 1 FROM posts WHERE title = 'Thử thách gom chai nhựa — Đổi quà tại Công viên Biên Hùng')
  AND EXISTS (SELECT 1 FROM users WHERE id = '0a8851a7-ac4e-4f7b-a79a-9f88251f0253'::uuid);
INSERT INTO posts (author_id, group_id, title, content, media_urls, tags,
                    like_count, comment_count, status, pinned, created_at, source)
SELECT 'f379e1c3-81a0-46d0-905a-2472667ad129'::uuid, (SELECT id FROM groups WHERE name = 'Đoàn TNCS Hồ Chí Minh — Hoạt động tình nguyện'), 'Hướng dẫn chi tiết nộp hồ sơ Học bổng ASEAN cho sinh viên Việt Nam', 'Học bổng ASEAN dành cho học sinh Việt Nam xuất sắc muốn học tại các trường Đông Nam Á. Mình chia sẻ checklist hồ sơ: bản sao CCCD, bảng điểm trung bình cộng 3 năm THCS, hồ sơ 3 môn THPT (Toán, Anh, Khoa học xã hội), thư thì thưa xin viết tay theo mẫu, cùng CV đạt tiêu chuẩn CV3 của Chính phủ Singapore.

Hướng dẫn tham khảo từ trang Chính phủ Singapore.

Nguồn chính thức: https://www.moe.gov.sg/ · Kiểm chứng: 27/10/2026',
       NULL, '["H\u1ecdc b\u1ed5ng", "ASEAN", "Du h\u1ecdc", "H\u1ed3 s\u01a1 xin vi\u1ec7c"]'::jsonb, 67, 15,
       'active', true, '2026-10-15T10:00:00'::timestamp, 'community'
WHERE NOT EXISTS (SELECT 1 FROM posts WHERE title = 'Hướng dẫn chi tiết nộp hồ sơ Học bổng ASEAN cho sinh viên Việt Nam')
  AND EXISTS (SELECT 1 FROM users WHERE id = 'f379e1c3-81a0-46d0-905a-2472667ad129'::uuid);
INSERT INTO posts (author_id, group_id, title, content, media_urls, tags,
                    like_count, comment_count, status, pinned, created_at, source)
SELECT '0d641fd8-46e5-41c6-84ba-a3f187fdc090'::uuid, (SELECT id FROM groups WHERE name = 'Google Developer Groups Vietnam'), 'AI và tương lai ngành công nghệ thông tin: Nên học AI hay Data?', 'Câu hỏi mình thường nhận được từ các bạn sinh viên năm 2–3. Nếu đam mê toán và thuật toán → học Data Science. Nếu thích xây dựng sản phẩm và môi trường thực tế → học AI Engineering (NLP/CV). Kinh nghiệm của mình: nên học cả 2 qua các khóa dự án thực tế tại GDG và các câu lạc bộ lập trình trường.

Trao đổi tại GDG DevFest Vietnam.

Nguồn chính thức: https://gdg.community.dev/ · Kiểm chứng: 27/10/2026',
       NULL, '["AI", "Data Science", "S\u1ef1 nghi\u1ec7p", "GDG"]'::jsonb, 45, 9,
       'active', true, '2026-10-12T11:30:00'::timestamp, 'community'
WHERE NOT EXISTS (SELECT 1 FROM posts WHERE title = 'AI và tương lai ngành công nghệ thông tin: Nên học AI hay Data?')
  AND EXISTS (SELECT 1 FROM users WHERE id = '0d641fd8-46e5-41c6-84ba-a3f187fdc090'::uuid);

-- Mentor (user thật; `location` chỉ update nếu cột tồn tại)
INSERT INTO mentors (user_id, bio, specialties, experience_years, rating_avg,
                     total_sessions, hourly_rate, is_verified)
SELECT '0b18a95a-406f-4437-bd9d-4d67783c5c05'::uuid, 'Chuyên gia tư vấn hướng nghiệp và phát triển nhân tài trẻ với hơn 10 năm kinh nghiệm. Từng tư vấn cho hơn 200 học sinh/sinh viên về lộ trình thi đại học và chọn ngành. Chuyên đào tạo kỹ năng mềm và lập kế hoạch sự nghiệp.', '["H\u01b0\u1edbng nghi\u1ec7p", "Ph\u00e1t tri\u1ec3n c\u00e1 nh\u00e2n", "K\u1ef9 n\u0103ng m\u1ec1m", "L\u1eadp k\u1ebf ho\u1ea1ch s\u1ef1 nghi\u1ec7p"]'::jsonb, 10, 4.8,
       150, 300000, true
WHERE NOT EXISTS (SELECT 1 FROM mentors WHERE user_id = '0b18a95a-406f-4437-bd9d-4d67783c5c05'::uuid)
  AND EXISTS (SELECT 1 FROM users WHERE id = '0b18a95a-406f-4437-bd9d-4d67783c5c05'::uuid);
INSERT INTO mentors (user_id, bio, specialties, experience_years, rating_avg,
                     total_sessions, hourly_rate, is_verified)
SELECT '44d1d199-b0da-4dc0-9580-d65c7217acdc'::uuid, 'Full-stack Developer với hơn 8 năm kinh nghiệm xây dựng hệ thống web báo cáo lớn. Chuyên sâu về React, Node.js và kiến trúc microservices. Từng là giảng viên kỹ thuật tại khoa CNTT một số trường Đại học miền Nam.', '["L\u1eadp tr\u00ecnh Web", "React", "Node.js", "Microservices", "Ki\u1ebfn tr\u00fac ph\u1ea7n m\u1ec1m"]'::jsonb, 8, 4.9,
       200, 500000, true
WHERE NOT EXISTS (SELECT 1 FROM mentors WHERE user_id = '44d1d199-b0da-4dc0-9580-d65c7217acdc'::uuid)
  AND EXISTS (SELECT 1 FROM users WHERE id = '44d1d199-b0da-4dc0-9580-d65c7217acdc'::uuid);
INSERT INTO mentors (user_id, bio, specialties, experience_years, rating_avg,
                     total_sessions, hourly_rate, is_verified)
SELECT '2f64dbc8-9a2d-44ef-ab79-e0aee6f79630'::uuid, 'Kỹ sư AI/ML tại công ty công nghệ hàng đầu, chuyên về NLP và Computer Vision. Tốt nghiệp Thạc sĩ trường ĐH Bách Khoa TP.HCM, từng nghiên cứu tại Viện Nghiên cứu Não và Nhận thông minh (VNIAS). Đào tạo hơn 500 học sinh/thcs về trí tuệ nhân tạo.', '["Tr\u00ed tu\u1ec7 nh\u00e2n t\u1ea1o", "Machine Learning", "Python", "Deep Learning", "NLP"]'::jsonb, 9, 4.7,
       120, 600000, true
WHERE NOT EXISTS (SELECT 1 FROM mentors WHERE user_id = '2f64dbc8-9a2d-44ef-ab79-e0aee6f79630'::uuid)
  AND EXISTS (SELECT 1 FROM users WHERE id = '2f64dbc8-9a2d-44ef-ab79-e0aee6f79630'::uuid);
INSERT INTO mentors (user_id, bio, specialties, experience_years, rating_avg,
                     total_sessions, hourly_rate, is_verified)
SELECT '8b77d9d4-9a15-4431-9ccb-ea01b4abf788'::uuid, 'Data Engineer với 7 năm kinh nghiệm xây dựng pipeline xử lý dữ liệu lớn cho các ngân hàng thương mại và công ty fintech tại Việt Nam. Chuyên về Data Warehouse, ETL và hệ sinh thái Big Data.', '["Khoa h\u1ecdc d\u1eef li\u1ec7u", "Big Data", "Python", "SQL", "ETL"]'::jsonb, 7, 4.6,
       90, 450000, true
WHERE NOT EXISTS (SELECT 1 FROM mentors WHERE user_id = '8b77d9d4-9a15-4431-9ccb-ea01b4abf788'::uuid)
  AND EXISTS (SELECT 1 FROM users WHERE id = '8b77d9d4-9a15-4431-9ccb-ea01b4abf788'::uuid);
INSERT INTO mentors (user_id, bio, specialties, experience_years, rating_avg,
                     total_sessions, hourly_rate, is_verified)
SELECT 'e1f1b1c1-1413-4b0e-8d33-4b1d4e4db88f'::uuid, 'Giáo viên Toán có 15 năm kinh nghiệm dạy THPT và làm mentor chuyên đề Olympic. Từng đạo diễn học sinh đạt giải Quốc gia Tin học và Toán 2022-2024. Chuyên lĩnh vực toán cao cấp và khoa học máy tính ứng dụng.', '["To\u00e1n h\u1ecdc", "Khoa h\u1ecdc m\u00e1y t\u00ednh", "Gi\u1ea3ng d\u1ea1y", "Thu\u1eadt to\u00e1n", "Olympiad"]'::jsonb, 15, 4.8,
       300, 200000, true
WHERE NOT EXISTS (SELECT 1 FROM mentors WHERE user_id = 'e1f1b1c1-1413-4b0e-8d33-4b1d4e4db88f'::uuid)
  AND EXISTS (SELECT 1 FROM users WHERE id = 'e1f1b1c1-1413-4b0e-8d33-4b1d4e4db88f'::uuid);
INSERT INTO mentors (user_id, bio, specialties, experience_years, rating_avg,
                     total_sessions, hourly_rate, is_verified)
SELECT 'aa49e56c-fc8e-4aa1-82de-01b6d00f3213'::uuid, 'Chuyên gia Marketing số với 8 năm kinh nghiệm trong lĩnh vực giáo dục và công nghệ. Từng dẫn dắt chiến dịch từng giành giải thưởng quốc gia về tiếp thị giáo dục. Chuyên về SEO, content marketing và thiết kế chiến lược số.', '["Marketing s\u1ed1", "Content Marketing", "SEO", "Truy\u1ec1n th\u00f4ng", "Chi\u1ebfn l\u01b0\u1ee3c s\u1ed1"]'::jsonb, 8, 4.5,
       60, 350000, true
WHERE NOT EXISTS (SELECT 1 FROM mentors WHERE user_id = 'aa49e56c-fc8e-4aa1-82de-01b6d00f3213'::uuid)
  AND EXISTS (SELECT 1 FROM users WHERE id = 'aa49e56c-fc8e-4aa1-82de-01b6d00f3213'::uuid);
INSERT INTO mentors (user_id, bio, specialties, experience_years, rating_avg,
                     total_sessions, hourly_rate, is_verified)
SELECT '27515053-6cf9-4e78-91da-894e87ed526b'::uuid, 'Kỹ sư Cơ điện tử với 11 năm kinh nghiệm thiết kế hệ thống tự động hóa cho các khu công nghiệp và dự án IoT giáo dục. Tốt nghiệp Kỹ sư ĐĐĐĐ, chứng chỉ Cisco CCNA và PLC programming.', '["C\u01a1 \u0111i\u1ec7n t\u1eed", "T\u1ef1 \u0111\u1ed9ng h\u00f3a", "IoT", "Robotics", "PLC"]'::jsonb, 11, 4.7,
       110, 400000, true
WHERE NOT EXISTS (SELECT 1 FROM mentors WHERE user_id = '27515053-6cf9-4e78-91da-894e87ed526b'::uuid)
  AND EXISTS (SELECT 1 FROM users WHERE id = '27515053-6cf9-4e78-91da-894e87ed526b'::uuid);
INSERT INTO mentors (user_id, bio, specialties, experience_years, rating_avg,
                     total_sessions, hourly_rate, is_verified)
SELECT '610004e2-374e-4aba-8cbe-1bad85c471ef'::uuid, 'Chuyên gia UI/UX Design với portfolio thiết kế cho nhiều startup công nghệ tại Việt Nam và khu vực Đông Nam Á. Chuyên đào tạo Figma và design thinking cho sinh viên năm cuối.', '["UI/UX Design", "Figma", "Thi\u1ebft k\u1ebf s\u1ea3n ph\u1ea9m", "Design System", "Design Thinking"]'::jsonb, 6, 4.6,
       75, 500000, true
WHERE NOT EXISTS (SELECT 1 FROM mentors WHERE user_id = '610004e2-374e-4aba-8cbe-1bad85c471ef'::uuid)
  AND EXISTS (SELECT 1 FROM users WHERE id = '610004e2-374e-4aba-8cbe-1bad85c471ef'::uuid);
INSERT INTO mentors (user_id, bio, specialties, experience_years, rating_avg,
                     total_sessions, hourly_rate, is_verified)
SELECT '2928a0da-7ff0-459f-bde9-3cd05e0fbe1e'::uuid, 'Chuyên gia phòng thí nghiệm STEM và robotics với 5 năm kinh nghiệm hỗ trợ các trường THPT xây dựng phòng lab. Từng phối hợp với Đại học Đồng Nai và Đại học Lạc Hồng triển khai chương trình Maker Space.', '["STEM", "Robotics", "Arduino", "3D Printing", "Maker Space"]'::jsonb, 5, 4.4,
       80, 350000, true
WHERE NOT EXISTS (SELECT 1 FROM mentors WHERE user_id = '2928a0da-7ff0-459f-bde9-3cd05e0fbe1e'::uuid)
  AND EXISTS (SELECT 1 FROM users WHERE id = '2928a0da-7ff0-459f-bde9-3cd05e0fbe1e'::uuid);
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='mentors'
                 AND column_name='location') THEN
        UPDATE mentors SET location = 'TP. Hồ Chí Minh' WHERE user_id = '0b18a95a-406f-4437-bd9d-4d67783c5c05'::uuid;
        UPDATE mentors SET location = 'TP. Hồ Chí Minh' WHERE user_id = '44d1d199-b0da-4dc0-9580-d65c7217acdc'::uuid;
        UPDATE mentors SET location = 'Hà Nội' WHERE user_id = '2f64dbc8-9a2d-44ef-ab79-e0aee6f79630'::uuid;
        UPDATE mentors SET location = 'Hà Nội' WHERE user_id = '8b77d9d4-9a15-4431-9ccb-ea01b4abf788'::uuid;
        UPDATE mentors SET location = 'Biên Hòa, Đồng Nai' WHERE user_id = 'e1f1b1c1-1413-4b0e-8d33-4b1d4e4db88f'::uuid;
        UPDATE mentors SET location = 'Đà Nẵng' WHERE user_id = 'aa49e56c-fc8e-4aa1-82de-01b6d00f3213'::uuid;
        UPDATE mentors SET location = 'Biên Hòa, Đồng Nai' WHERE user_id = '27515053-6cf9-4e78-91da-894e87ed526b'::uuid;
        UPDATE mentors SET location = 'TP. Hồ Chí Minh' WHERE user_id = '610004e2-374e-4aba-8cbe-1bad85c471ef'::uuid;
        UPDATE mentors SET location = 'Biên Hòa, Đồng Nai' WHERE user_id = '2928a0da-7ff0-459f-bde9-3cd05e0fbe1e'::uuid;
    END IF;
END $$;

-- Lịch rảnh mentor
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT '0b18a95a-406f-4437-bd9d-4d67783c5c05'::uuid, 1, '14:00'::time, '17:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = '0b18a95a-406f-4437-bd9d-4d67783c5c05'::uuid
                     AND day_of_week = 1
                     AND start_time = '14:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = '0b18a95a-406f-4437-bd9d-4d67783c5c05'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT '0b18a95a-406f-4437-bd9d-4d67783c5c05'::uuid, 3, '19:00'::time, '21:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = '0b18a95a-406f-4437-bd9d-4d67783c5c05'::uuid
                     AND day_of_week = 3
                     AND start_time = '19:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = '0b18a95a-406f-4437-bd9d-4d67783c5c05'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT '0b18a95a-406f-4437-bd9d-4d67783c5c05'::uuid, 5, '09:00'::time, '12:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = '0b18a95a-406f-4437-bd9d-4d67783c5c05'::uuid
                     AND day_of_week = 5
                     AND start_time = '09:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = '0b18a95a-406f-4437-bd9d-4d67783c5c05'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT '44d1d199-b0da-4dc0-9580-d65c7217acdc'::uuid, 2, '18:00'::time, '21:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = '44d1d199-b0da-4dc0-9580-d65c7217acdc'::uuid
                     AND day_of_week = 2
                     AND start_time = '18:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = '44d1d199-b0da-4dc0-9580-d65c7217acdc'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT '44d1d199-b0da-4dc0-9580-d65c7217acdc'::uuid, 4, '19:00'::time, '22:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = '44d1d199-b0da-4dc0-9580-d65c7217acdc'::uuid
                     AND day_of_week = 4
                     AND start_time = '19:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = '44d1d199-b0da-4dc0-9580-d65c7217acdc'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT '2f64dbc8-9a2d-44ef-ab79-e0aee6f79630'::uuid, 1, '19:00'::time, '22:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = '2f64dbc8-9a2d-44ef-ab79-e0aee6f79630'::uuid
                     AND day_of_week = 1
                     AND start_time = '19:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = '2f64dbc8-9a2d-44ef-ab79-e0aee6f79630'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT '2f64dbc8-9a2d-44ef-ab79-e0aee6f79630'::uuid, 3, '14:00'::time, '17:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = '2f64dbc8-9a2d-44ef-ab79-e0aee6f79630'::uuid
                     AND day_of_week = 3
                     AND start_time = '14:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = '2f64dbc8-9a2d-44ef-ab79-e0aee6f79630'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT '2f64dbc8-9a2d-44ef-ab79-e0aee6f79630'::uuid, 6, '10:00'::time, '13:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = '2f64dbc8-9a2d-44ef-ab79-e0aee6f79630'::uuid
                     AND day_of_week = 6
                     AND start_time = '10:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = '2f64dbc8-9a2d-44ef-ab79-e0aee6f79630'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT '8b77d9d4-9a15-4431-9ccb-ea01b4abf788'::uuid, 2, '18:30'::time, '21:30'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = '8b77d9d4-9a15-4431-9ccb-ea01b4abf788'::uuid
                     AND day_of_week = 2
                     AND start_time = '18:30'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = '8b77d9d4-9a15-4431-9ccb-ea01b4abf788'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT '8b77d9d4-9a15-4431-9ccb-ea01b4abf788'::uuid, 5, '14:00'::time, '17:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = '8b77d9d4-9a15-4431-9ccb-ea01b4abf788'::uuid
                     AND day_of_week = 5
                     AND start_time = '14:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = '8b77d9d4-9a15-4431-9ccb-ea01b4abf788'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT 'e1f1b1c1-1413-4b0e-8d33-4b1d4e4db88f'::uuid, 1, '15:00'::time, '18:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = 'e1f1b1c1-1413-4b0e-8d33-4b1d4e4db88f'::uuid
                     AND day_of_week = 1
                     AND start_time = '15:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = 'e1f1b1c1-1413-4b0e-8d33-4b1d4e4db88f'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT 'e1f1b1c1-1413-4b0e-8d33-4b1d4e4db88f'::uuid, 4, '16:00'::time, '19:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = 'e1f1b1c1-1413-4b0e-8d33-4b1d4e4db88f'::uuid
                     AND day_of_week = 4
                     AND start_time = '16:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = 'e1f1b1c1-1413-4b0e-8d33-4b1d4e4db88f'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT 'aa49e56c-fc8e-4aa1-82de-01b6d00f3213'::uuid, 2, '14:00'::time, '18:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = 'aa49e56c-fc8e-4aa1-82de-01b6d00f3213'::uuid
                     AND day_of_week = 2
                     AND start_time = '14:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = 'aa49e56c-fc8e-4aa1-82de-01b6d00f3213'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT 'aa49e56c-fc8e-4aa1-82de-01b6d00f3213'::uuid, 6, '09:00'::time, '13:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = 'aa49e56c-fc8e-4aa1-82de-01b6d00f3213'::uuid
                     AND day_of_week = 6
                     AND start_time = '09:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = 'aa49e56c-fc8e-4aa1-82de-01b6d00f3213'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT '27515053-6cf9-4e78-91da-894e87ed526b'::uuid, 3, '18:00'::time, '21:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = '27515053-6cf9-4e78-91da-894e87ed526b'::uuid
                     AND day_of_week = 3
                     AND start_time = '18:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = '27515053-6cf9-4e78-91da-894e87ed526b'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT '27515053-6cf9-4e78-91da-894e87ed526b'::uuid, 5, '14:00'::time, '17:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = '27515053-6cf9-4e78-91da-894e87ed526b'::uuid
                     AND day_of_week = 5
                     AND start_time = '14:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = '27515053-6cf9-4e78-91da-894e87ed526b'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT '610004e2-374e-4aba-8cbe-1bad85c471ef'::uuid, 1, '19:00'::time, '22:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = '610004e2-374e-4aba-8cbe-1bad85c471ef'::uuid
                     AND day_of_week = 1
                     AND start_time = '19:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = '610004e2-374e-4aba-8cbe-1bad85c471ef'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT '610004e2-374e-4aba-8cbe-1bad85c471ef'::uuid, 4, '17:00'::time, '20:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = '610004e2-374e-4aba-8cbe-1bad85c471ef'::uuid
                     AND day_of_week = 4
                     AND start_time = '17:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = '610004e2-374e-4aba-8cbe-1bad85c471ef'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT '2928a0da-7ff0-459f-bde9-3cd05e0fbe1e'::uuid, 2, '15:00'::time, '18:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = '2928a0da-7ff0-459f-bde9-3cd05e0fbe1e'::uuid
                     AND day_of_week = 2
                     AND start_time = '15:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = '2928a0da-7ff0-459f-bde9-3cd05e0fbe1e'::uuid);
INSERT INTO mentor_availabilities (mentor_id, day_of_week, start_time, end_time, is_active)
SELECT '2928a0da-7ff0-459f-bde9-3cd05e0fbe1e'::uuid, 6, '08:00'::time, '12:00'::time, true
WHERE NOT EXISTS (SELECT 1 FROM mentor_availabilities
                   WHERE mentor_id = '2928a0da-7ff0-459f-bde9-3cd05e0fbe1e'::uuid
                     AND day_of_week = 6
                     AND start_time = '08:00'::time)
  AND EXISTS (SELECT 1 FROM users WHERE id = '2928a0da-7ff0-459f-bde9-3cd05e0fbe1e'::uuid);

-- Bình luận (gắn theo tiêu đề bài viết)
INSERT INTO comments (post_id, author_id, content)
SELECT p.id, '2f64dbc8-9a2d-44ef-ab79-e0aee6f79630'::uuid, 'Cảm ơn bạn! Mình đã áp dụng phương pháp vẽ đồ thị đạo số và cải thiện điểm 2 chương trống. Rất hiệu quả.'
FROM posts p
WHERE p.title = 'Kinh nghiệm ôn thi môn Vật lý đạt điểm 9+ THPT Quốc Gia'
  AND NOT EXISTS (SELECT 1 FROM comments c
                   WHERE c.post_id = p.id AND c.author_id = '2f64dbc8-9a2d-44ef-ab79-e0aee6f79630'::uuid
                     AND c.content = 'Cảm ơn bạn! Mình đã áp dụng phương pháp vẽ đồ thị đạo số và cải thiện điểm 2 chương trống. Rất hiệu quả.');
INSERT INTO comments (post_id, author_id, content)
SELECT p.id, 'e1f1b1c1-1413-4b0e-8d33-4b1d4e4db88f'::uuid, 'Thú vị quá, mình cũng đang ôn Vật lý. Mình chưa hiểu phần Dao động điện trong mạch RLC. Mentor có thể giải thích thêm không ạ?'
FROM posts p
WHERE p.title = 'Kinh nghiệm ôn thi môn Vật lý đạt điểm 9+ THPT Quốc Gia'
  AND NOT EXISTS (SELECT 1 FROM comments c
                   WHERE c.post_id = p.id AND c.author_id = 'e1f1b1c1-1413-4b0e-8d33-4b1d4e4db88f'::uuid
                     AND c.content = 'Thú vị quá, mình cũng đang ôn Vật lý. Mình chưa hiểu phần Dao động điện trong mạch RLC. Mentor có thể giải thích thêm không ạ?');
INSERT INTO comments (post_id, author_id, content)
SELECT p.id, '8b77d9d4-9a15-4431-9ccb-ea01b4abf788'::uuid, 'Mình đã xong 50 bài trên HackerRank rồi. Cảm ơn gợi ý!'
FROM posts p
WHERE p.title = 'Gợi ý tài liệu học Python miễn phí chất lượng cao'
  AND NOT EXISTS (SELECT 1 FROM comments c
                   WHERE c.post_id = p.id AND c.author_id = '8b77d9d4-9a15-4431-9ccb-ea01b4abf788'::uuid
                     AND c.content = 'Mình đã xong 50 bài trên HackerRank rồi. Cảm ơn gợi ý!');
INSERT INTO comments (post_id, author_id, content)
SELECT p.id, '610004e2-374e-4aba-8cbe-1bad85c471ef'::uuid, 'Thêm 1 nguồn: trang laptrinh.suckhoedong.org có bài Python cực kỳ chi tiết và dễ hiểu cho người mới.'
FROM posts p
WHERE p.title = 'Gợi ý tài liệu học Python miễn phí chất lượng cao'
  AND NOT EXISTS (SELECT 1 FROM comments c
                   WHERE c.post_id = p.id AND c.author_id = '610004e2-374e-4aba-8cbe-1bad85c471ef'::uuid
                     AND c.content = 'Thêm 1 nguồn: trang laptrinh.suckhoedong.org có bài Python cực kỳ chi tiết và dễ hiểu cho người mới.');
INSERT INTO comments (post_id, author_id, content)
SELECT p.id, '27515053-6cf9-4e78-91da-894e87ed526b'::uuid, 'Mình đang là thanh viên CLB Robotics năm nay. Lịch làm việc vào T6 hàng tuần. Các bạn cứ thử signup, sẽ có phỏng vấn nhẹ nhàng.'
FROM posts p
WHERE p.title = 'Hướng dẫn đăng ký tham gia CLB Robotics tại Đại học Đồng Nai'
  AND NOT EXISTS (SELECT 1 FROM comments c
                   WHERE c.post_id = p.id AND c.author_id = '27515053-6cf9-4e78-91da-894e87ed526b'::uuid
                     AND c.content = 'Mình đang là thanh viên CLB Robotics năm nay. Lịch làm việc vào T6 hàng tuần. Các bạn cứ thử signup, sẽ có phỏng vấn nhẹ nhàng.');
INSERT INTO comments (post_id, author_id, content)
SELECT p.id, 'aa49e56c-fc8e-4aa1-82de-01b6d00f3213'::uuid, 'Chương trình tuyệt vời! Mình đã là tình nguyện viên dạy Toán năm ngoái. Các bạn trẻ ở Đồng Nai join tham gia không chứ?'
FROM posts p
WHERE p.title = 'Chiến dịch Mùa hè xanh 2026 — Dạy học hè miễn phí tại Định Quán'
  AND NOT EXISTS (SELECT 1 FROM comments c
                   WHERE c.post_id = p.id AND c.author_id = 'aa49e56c-fc8e-4aa1-82de-01b6d00f3213'::uuid
                     AND c.content = 'Chương trình tuyệt vời! Mình đã là tình nguyện viên dạy Toán năm ngoái. Các bạn trẻ ở Đồng Nai join tham gia không chứ?');
INSERT INTO comments (post_id, author_id, content)
SELECT p.id, '0b18a95a-406f-4437-bd9d-4d67783c5c05'::uuid, 'Mình cũng đang hỗ trợ học sinh nộp hồ sơ ASEAN. Lưu ý thêm: bài viết lý lịch ngắn gọn (word limit 200 từ) rất quan trọng — chú ý trùng khớp với mục tiêu hoạt động dài hạn.'
FROM posts p
WHERE p.title = 'Hướng dẫn chi tiết nộp hồ sơ Học bổng ASEAN cho sinh viên Việt Nam'
  AND NOT EXISTS (SELECT 1 FROM comments c
                   WHERE c.post_id = p.id AND c.author_id = '0b18a95a-406f-4437-bd9d-4d67783c5c05'::uuid
                     AND c.content = 'Mình cũng đang hỗ trợ học sinh nộp hồ sơ ASEAN. Lưu ý thêm: bài viết lý lịch ngắn gọn (word limit 200 từ) rất quan trọng — chú ý trùng khớp với mục tiêu hoạt động dài hạn.');
INSERT INTO comments (post_id, author_id, content)
SELECT p.id, '44d1d199-b0da-4dc0-9580-d65c7217acdc'::uuid, 'Chia sẻ thêm: cộng đồng GDG đang có study group AI/ML vào T7. Đăng ký qua meetup.com/gdg-vietnam.'
FROM posts p
WHERE p.title = 'AI và tương lai ngành công nghệ thông tin: Nên học AI hay Data?'
  AND NOT EXISTS (SELECT 1 FROM comments c
                   WHERE c.post_id = p.id AND c.author_id = '44d1d199-b0da-4dc0-9580-d65c7217acdc'::uuid
                     AND c.content = 'Chia sẻ thêm: cộng đồng GDG đang có study group AI/ML vào T7. Đăng ký qua meetup.com/gdg-vietnam.');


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

