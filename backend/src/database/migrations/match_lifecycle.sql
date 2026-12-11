-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- ============================================================================
-- EduMap — Vòng đời ghép nối (ImpactMatch + Resource Exchange)
--
-- Mục đích: hai module trước đây chỉ có trạng thái tạo-ban-đầu, không có
-- đường đổi trạng thái. Endpoint mới:
--   PATCH /api/impact-match/needs/{id}/status      open | matched | funded | closed
--   PATCH /api/resource-exchange/matches/{id}/status pending | accepted | rejected | completed
--   POST  /api/resource-exchange/matches           lưu cặp ghép (pending)
--
-- Mọi bước idempotent + bọc DO ... EXCEPTION (production đã lệch schema.sql —
-- xem AGENTS.md §41), nên chạy lại trên Supabase nhiều lần vô hại.
--
-- CÁCH DÙNG
--   Supabase → SQL Editor → New query → dán file này → Run.
--   Nên pg_dump backup trước (Database → Backups).
-- ============================================================================

-- 1. sponsor_needs.status — thêm CHECK constraint cho 4 trạng thái vòng đời.
--    KHÔNG đặt NOT NULL / DEFAULT (production đã có DEFAULT 'open' từ seed).
--    Chỉ tạo constraint khi chưa có, và bỏ qua dòng cũ có giá trị lạ
--    (đặt mọi giá trị ngoài tập về 'open' trước khi siết).
DO $$
BEGIN
    IF to_regclass('public.sponsor_needs') IS NOT NULL THEN
        UPDATE sponsor_needs
           SET status = 'open'
         WHERE status IS NULL
            OR LOWER(status) NOT IN ('open', 'matched', 'funded', 'closed');

        IF NOT EXISTS (
            SELECT 1 FROM pg_constraint
             WHERE conname = 'chk_sponsor_needs_status'
               AND conrelid = 'sponsor_needs'::regclass
        ) THEN
            ALTER TABLE sponsor_needs
                ADD CONSTRAINT chk_sponsor_needs_status
                CHECK (status IN ('open', 'matched', 'funded', 'closed'));
        END IF;
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'sponsor_needs status constraint: %', SQLERRM;
END $$;

-- 2. sponsor_needs.id / updated_at — production chưa có DEFAULT (lớp drift
--    giống user_files ở §34.2). Backend luôn ghi id + NOW() tường minh, nhưng
--    DEFAULT giúp mọi INSERT khác (seed, SQL tay) không chết NOT NULL.
DO $$
DECLARE id_type TEXT;
BEGIN
    IF to_regclass('public.sponsor_needs') IS NOT NULL THEN
        SELECT data_type INTO id_type FROM information_schema.columns
         WHERE table_schema='public' AND table_name='sponsor_needs' AND column_name='id';
        IF id_type = 'uuid' THEN
            ALTER TABLE sponsor_needs ALTER COLUMN id SET DEFAULT uuid_generate_v4();
        ELSIF id_type = 'text' THEN
            ALTER TABLE sponsor_needs ALTER COLUMN id SET DEFAULT gen_random_uuid()::text;
        END IF;
        ALTER TABLE sponsor_needs ALTER COLUMN updated_at SET DEFAULT NOW();
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'sponsor_needs defaults: %', SQLERRM;
END $$;

-- 3. resource_matches.status — 4 trạng thái của cặp ghép.
DO $$
BEGIN
    IF to_regclass('public.resource_matches') IS NOT NULL THEN
        UPDATE resource_matches
           SET status = 'pending'
         WHERE status IS NULL
            OR LOWER(status) NOT IN ('pending', 'accepted', 'rejected', 'completed');

        IF NOT EXISTS (
            SELECT 1 FROM pg_constraint
             WHERE conname = 'chk_resource_matches_status'
               AND conrelid = 'resource_matches'::regclass
        ) THEN
            ALTER TABLE resource_matches
                ADD CONSTRAINT chk_resource_matches_status
                CHECK (status IN ('pending', 'accepted', 'rejected', 'completed'));
        END IF;
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'resource_matches status constraint: %', SQLERRM;
END $$;

-- 4. resource_matches.id / updated_at defaults.
DO $$
DECLARE id_type TEXT;
BEGIN
    IF to_regclass('public.resource_matches') IS NOT NULL THEN
        SELECT data_type INTO id_type FROM information_schema.columns
         WHERE table_schema='public' AND table_name='resource_matches' AND column_name='id';
        IF id_type = 'uuid' THEN
            ALTER TABLE resource_matches ALTER COLUMN id SET DEFAULT uuid_generate_v4();
        ELSIF id_type = 'text' THEN
            ALTER TABLE resource_matches ALTER COLUMN id SET DEFAULT gen_random_uuid()::text;
        END IF;
        ALTER TABLE resource_matches ALTER COLUMN updated_at SET DEFAULT NOW();
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'resource_matches defaults: %', SQLERRM;
END $$;

-- 5. Index cho truy vấn vòng đời (danh sách lọc theo status + join chủ sở hữu).
DO $$
BEGIN
    IF to_regclass('public.resource_matches') IS NOT NULL THEN
        CREATE INDEX IF NOT EXISTS idx_resource_matches_status ON resource_matches(status);
        CREATE INDEX IF NOT EXISTS idx_resource_matches_pair
            ON resource_matches(resource_id, request_id);
    END IF;
    IF to_regclass('public.sponsor_needs') IS NOT NULL THEN
        CREATE INDEX IF NOT EXISTS idx_sponsor_needs_status ON sponsor_needs(status);
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'match lifecycle indexes: %', SQLERRM;
END $$;
