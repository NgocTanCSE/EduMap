-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- ============================================================================
-- EduMap — DỌN DỮ LIỆU RÁC trên production (chạy hằng đêm)
-- Sinh tự động 2026-12-12 bởi scripts/export_production_sql.py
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
