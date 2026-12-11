-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- ============================================================================
-- EduMap — Cột liên hệ cho POI bản đồ (website / phone / opening_hours)
--
-- Overpass đã trả sẵn các tag `website`, `phone`, `contact:*`,
-- `opening_hours`, `addr:district`, `addr:province` cho mỗi phần tử OSM —
-- crawler chỉ cần ghi xuống thay vì vứt đi. Không tốn thêm request nào.
--
-- `locations` thiếu `district` / `province` (map_points đã có).
--
-- Toàn bộ idempotent, bọc DO ... EXCEPTION (production lệch schema.sql — §41),
-- nên chạy lại trên Supabase nhiều lần vô hại.
-- ============================================================================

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
