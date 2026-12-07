-- ============================================================================
-- EduMap — DỌN DỮ LIỆU RÁC trên production (chạy hằng đêm)
-- Sinh tự động 2026-12-07 bởi scripts/export_production_sql.py
-- Chạy: psql "$SUPABASE_URL" -f backend/src/database/migrations/cleanup_production.sql
-- Idempotent, không xoá dữ liệu người dùng tạo (created_by IS NOT NULL).
-- ============================================================================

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

-- 1L. Tách toạ độ các chiến dịch "Toàn quốc" bị chồng (§30) -------------------
-- green_challenges / summer_campaigns: mọi chiến dịch đều được seed ở
-- 21.0285/105.8342, nên 4-5 ghim nằm đè lên nhau tại Hà Nội. Dùng toạ độ thật
-- của địa danh được nêu trong tên/địa chỉ.

DO $$
BEGIN
    UPDATE green_challenges SET lat = 21.0285, lng = 105.8342
     WHERE title LIKE 'Giờ Trái đất%';
    UPDATE green_challenges SET lat = 21.0245, lng = 105.8412
     WHERE title LIKE 'Tết trồng cây%';
    UPDATE green_challenges SET lat = 16.0544, lng = 108.2022
     WHERE title LIKE 'Chiến dịch Làm cho thế giới sạch hơn%';
    UPDATE green_challenges SET lat = 10.7769, lng = 106.7009
     WHERE title LIKE 'Ngày Môi trường Thế giới%';
EXCEPTION WHEN others THEN
    RAISE WARNING 'spread green coords: %', SQLERRM;
END $$;

DO $$
BEGIN
    UPDATE summer_campaigns SET lat = 10.7769, lng = 106.7009
     WHERE name LIKE 'Mùa hè xanh%';
    UPDATE summer_campaigns SET lat = 20.8449, lng = 106.6881
     WHERE name LIKE 'Hoa phượng đỏ%';
    UPDATE summer_campaigns SET lat = 20.9101, lng = 107.1839
     WHERE name LIKE 'Kỳ nghỉ hồng%';
    UPDATE summer_campaigns SET lat = 16.4637, lng = 107.5909
     WHERE name LIKE 'Hành quân xanh%';
    UPDATE summer_campaigns SET lat = 21.1861, lng = 105.8636
     WHERE name LIKE 'Xuân tình nguyện%';
EXCEPTION WHEN others THEN
    RAISE WARNING 'spread summer coords: %', SQLERRM;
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
