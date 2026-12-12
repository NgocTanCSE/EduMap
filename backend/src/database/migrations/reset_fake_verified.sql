-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- ============================================================================
-- EduMap — Hạ cờ "đã xác minh" (verified) đang bật mà KHÔNG có bằng chứng
--
-- Bối cảnh: seed cũ (`scripts/generate_seed.py` → `seed.sql`) ghi
-- `verified = true` cho 46 POI curated (trường/thư viện/quán). Những dòng này
-- KHÔNG có `verification` record và KHÔNG có `source_url` OSM, nên cờ của chúng
-- chỉ là nhãn trang trí.
--
-- `crawlers/verify_pois.py` chỉ đụng dòng crawler (`created_by IS NULL`) nên nó
-- KHÔNG BAO GIỜ dọn các dòng curated trên. Bước 1R trong
-- `cleanup_production.sql` làm việc đó hằng đêm; file này là bản chạy tay một
-- lần để hạ cờ ngay, không phải chờ workflow.
--
-- Chỉ đụng cờ, KHÔNG xoá dòng, KHÔNG sửa toạ độ/tên/mô tả. Idempotent: chạy
-- lại không đổi gì. Cùng logic với 1R (giữ cờ nếu verification.status =
-- 'confirmed', tức POI đã được OSM + Wikidata đối chiếu thật).
-- ============================================================================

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

-- Kiểm tra nhanh sau khi chạy:
--   SELECT count(*) FILTER (WHERE verified) AS still_verified,
--          count(*) FILTER (WHERE verified AND verification->>'status' = 'confirmed') AS proven
--   FROM map_points;
