-- Chạy thủ công trên Supabase/Postgres production. Idempotent.
--
-- Bug trên host (2026-12-03): POST /api/storage/upload →
--   null value in column "id" of relation "user_files" violates not-null constraint
-- Nguyên nhân gốc: bảng trong production lệch so với schema.sql — một số bảng
-- KHÔNG có DEFAULT uuid_generate_v4() cho cột id (tạo bởi đường khác không
-- load schema.sql). Code Rust trỏ 58 INSERT không truyền id (phụ thuộc DEFAULT).
-- Sửa code 58 chỗ = rủi ro cao; sửa 1 migration này = đảm bảo DEFAULT tồn tại
-- cho MỌI bảng, code không đổi.
--
-- An toàn: chỉ ALTER các cột uuid NOT NULL đang THIẾU default. Chạy lại không lỗi.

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
         AND kcu.constraint_type = tc.constraint_type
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
        RAISE NOTICE 'set default: %.%', r.table_name, r.column_name;
    END LOOP;
END $$;

-- Kiểm chứng sau khi chạy (phải ra 0 dòng):
-- SELECT table_name, column_name FROM information_schema.columns
--  WHERE table_schema='public' AND data_type='uuid' AND column_default IS NULL
--    AND is_nullable='NO';
