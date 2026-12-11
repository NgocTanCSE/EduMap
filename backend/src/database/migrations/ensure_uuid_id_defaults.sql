-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- Chạy thủ công trên Supabase/Postgres production. Idempotent.
--
-- Bug trên host (2026-12-03): POST /api/storage/upload →
--   1) null value in column "id" ... violates not-null constraint
--   2) (sau khi id fix) null value in column "created_at" ...
-- Nguyên nhân gốc: bảng production lệch schema.sql — một số cột NOT NULL
-- THIẾU DEFAULT (id uuid, created_at timestamptz). Code Rust trỏ 58 INSERT
-- không truyền id (phụ thuộc DEFAULT). Sửa 58 chỗ code = rủi ro cao;
-- 1 migration này đảm bảo DEFAULT tồn tại cho mọi cột, code không đổi.
--
-- An toàn: chỉ ALTER cột NOT NULL đang THIẾU default. Chạy lại không lỗi.

-- 1. id uuid PK NOT NULL thiếu DEFAULT uuid_generate_v4()
DO $$
DECLARE r RECORD;
BEGIN
    FOR r IN
        SELECT c.table_name, c.column_name
        FROM information_schema.columns c
        JOIN information_schema.table_constraints tc
          ON tc.table_schema = c.table_schema
         AND tc.table_name = c.table_name
         AND tc.constraint_type = 'PRIMARY KEY'
        JOIN information_schema.key_column_usage kcu
          ON kcu.table_schema = tc.table_schema
         AND kcu.table_name = tc.table_name
         AND kcu.constraint_name = tc.constraint_name
         AND kcu.column_name = c.column_name
        WHERE c.table_schema = 'public'
          AND c.data_type = 'uuid'
          AND c.column_default IS NULL
          AND c.is_nullable = 'NO'
    LOOP
        EXECUTE format(
            'ALTER TABLE %I ALTER COLUMN %I SET DEFAULT uuid_generate_v4()',
            r.table_name, r.column_name
        );
        RAISE NOTICE 'id default set: %.%', r.table_name, r.column_name;
    END LOOP;
EXCEPTION WHEN others THEN
    RAISE WARNING 'ensure id defaults: %', SQLERRM;
END $$;

-- 2. created_at/updated_at (timestamp with time zone) NOT NULL thiếu DEFAULT NOW()
DO $$
DECLARE r RECORD;
BEGIN
    FOR r IN
        SELECT c.table_name, c.column_name
        FROM information_schema.columns c
        WHERE c.table_schema = 'public'
          AND c.data_type = 'timestamp with time zone'
          AND c.column_default IS NULL
          AND c.is_nullable = 'NO'
          AND c.column_name IN ('created_at', 'updated_at')
    LOOP
        EXECUTE format(
            'ALTER TABLE %I ALTER COLUMN %I SET DEFAULT NOW()',
            r.table_name, r.column_name
        );
        RAISE NOTICE 'timestamp default set: %.%', r.table_name, r.column_name;
    END LOOP;
EXCEPTION WHEN others THEN
    RAISE WARNING 'ensure timestamp defaults: %', SQLERRM;
END $$;

-- Kiểm chứng sau khi chạy (phải ra 0 dòng):
-- SELECT table_name, column_name FROM information_schema.columns
--  WHERE table_schema='public' AND column_default IS NULL AND is_nullable='NO'
--    AND (data_type='uuid' OR (data_type='timestamp with time zone'
--         AND column_name IN ('created_at','updated_at')));
