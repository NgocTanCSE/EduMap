-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- ==========================================================================
-- EduMap — FILE VÁ DUY NHẤT chạy trên Supabase (SQL Editor → Run)
-- Ngày: 2026-12-10 · Idempotent (chạy lại vô hại, không cần backup)
--
-- Gộp 2 bản vá gốc của tình trạng "production lệch schema.sql":
--
--   A) Tạo 5 enum type mà module nghề nghiệp cần nhưng production thiếu.
--      Triệu chứng trước khi vá (500 khi ghi):
--        POST /api/career/user-skills   -> type "skill_proficiency_enum" does not exist
--        POST /api/career/user-careers  -> type "user_career_status_enum" does not exist
--        POST /api/career/applications  -> type "application_status_enum" does not exist
--        POST /api/career/jobs (staff)  -> type "job_type_enum" does not exist
--
--   B) Bổ sung DEFAULT còn thiếu cho cột id (uuid PK) và created_at/updated_at
--      (NOT NULL) trên toàn DB. Triệu chứng trước khi vá:
--        POST /api/bookmarks, /api/storage/upload … -> null value in column "id"
--        (và sau đó) null value in column "created_at"
--
-- Mọi câu đều bọc DO … EXCEPTION nên một chỗ lệch không chặn phần còn lại.
-- Không xoá / không đổi dữ liệu hiện có.
-- ==========================================================================

-- ==========================================================================
-- A. TẠO 5 ENUM TYPE (bỏ qua nếu đã tồn tại)
-- ==========================================================================
DO $$ BEGIN
    CREATE TYPE job_type_enum AS ENUM ('full_time', 'part_time', 'internship', 'freelance', 'contract', 'course');
EXCEPTION WHEN duplicate_object THEN RAISE NOTICE 'job_type_enum: da ton tai, bo qua';
WHEN others THEN RAISE WARNING 'job_type_enum: %', SQLERRM; END $$;

DO $$ BEGIN
    CREATE TYPE job_status_enum AS ENUM ('active', 'inactive', 'closed', 'pending');
EXCEPTION WHEN duplicate_object THEN RAISE NOTICE 'job_status_enum: da ton tai, bo qua';
WHEN others THEN RAISE WARNING 'job_status_enum: %', SQLERRM; END $$;

DO $$ BEGIN
    CREATE TYPE user_career_status_enum AS ENUM ('active', 'inactive', 'completed');
EXCEPTION WHEN duplicate_object THEN RAISE NOTICE 'user_career_status_enum: da ton tai, bo qua';
WHEN others THEN RAISE WARNING 'user_career_status_enum: %', SQLERRM; END $$;

DO $$ BEGIN
    CREATE TYPE skill_proficiency_enum AS ENUM ('beginner', 'intermediate', 'advanced', 'expert');
EXCEPTION WHEN duplicate_object THEN RAISE NOTICE 'skill_proficiency_enum: da ton tai, bo qua';
WHEN others THEN RAISE WARNING 'skill_proficiency_enum: %', SQLERRM; END $$;

DO $$ BEGIN
    CREATE TYPE application_status_enum AS ENUM ('pending', 'reviewed', 'accepted', 'rejected', 'withdrawn');
EXCEPTION WHEN duplicate_object THEN RAISE NOTICE 'application_status_enum: da ton tai, bo qua';
WHEN others THEN RAISE WARNING 'application_status_enum: %', SQLERRM; END $$;

-- ==========================================================================
-- A2. Chỉ chuyển cột sang enum đúng khi nó đang là MỘT ENUM KHÁC (không đụng
--     cột text/varchar vì Postgres tự nhận giá trị enum cho cột text).
-- ==========================================================================
DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema = 'public' AND table_name = 'jobs'
                 AND column_name = 'job_type' AND data_type = 'USER-DEFINED'
                 AND udt_name <> 'job_type_enum') THEN
        ALTER TABLE jobs ALTER COLUMN job_type DROP DEFAULT;
        ALTER TABLE jobs ALTER COLUMN job_type TYPE job_type_enum
            USING (CASE WHEN job_type::text IN ('full_time', 'part_time', 'internship', 'freelance', 'contract', 'course')
                        THEN job_type::text::job_type_enum ELSE 'full_time'::job_type_enum END);
        ALTER TABLE jobs ALTER COLUMN job_type SET DEFAULT 'full_time';
        RAISE NOTICE 'jobs.job_type -> job_type_enum';
    END IF;
EXCEPTION WHEN others THEN RAISE WARNING 'jobs.job_type: %', SQLERRM; END $$;

DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema = 'public' AND table_name = 'jobs'
                 AND column_name = 'status' AND data_type = 'USER-DEFINED'
                 AND udt_name <> 'job_status_enum') THEN
        ALTER TABLE jobs ALTER COLUMN status DROP DEFAULT;
        ALTER TABLE jobs ALTER COLUMN status TYPE job_status_enum
            USING (CASE WHEN status::text IN ('active', 'inactive', 'closed', 'pending')
                        THEN status::text::job_status_enum ELSE 'active'::job_status_enum END);
        ALTER TABLE jobs ALTER COLUMN status SET DEFAULT 'active';
        RAISE NOTICE 'jobs.status -> job_status_enum';
    END IF;
EXCEPTION WHEN others THEN RAISE WARNING 'jobs.status: %', SQLERRM; END $$;

DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema = 'public' AND table_name = 'user_careers'
                 AND column_name = 'status' AND data_type = 'USER-DEFINED'
                 AND udt_name <> 'user_career_status_enum') THEN
        ALTER TABLE user_careers ALTER COLUMN status DROP DEFAULT;
        ALTER TABLE user_careers ALTER COLUMN status TYPE user_career_status_enum
            USING (CASE WHEN status::text IN ('active', 'inactive', 'completed')
                        THEN status::text::user_career_status_enum ELSE 'active'::user_career_status_enum END);
        ALTER TABLE user_careers ALTER COLUMN status SET DEFAULT 'active';
        RAISE NOTICE 'user_careers.status -> user_career_status_enum';
    END IF;
EXCEPTION WHEN others THEN RAISE WARNING 'user_careers.status: %', SQLERRM; END $$;

DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema = 'public' AND table_name = 'user_skills'
                 AND column_name = 'proficiency_level' AND data_type = 'USER-DEFINED'
                 AND udt_name <> 'skill_proficiency_enum') THEN
        ALTER TABLE user_skills ALTER COLUMN proficiency_level DROP DEFAULT;
        ALTER TABLE user_skills ALTER COLUMN proficiency_level TYPE skill_proficiency_enum
            USING (CASE WHEN proficiency_level::text IN ('beginner', 'intermediate', 'advanced', 'expert')
                        THEN proficiency_level::text::skill_proficiency_enum ELSE 'beginner'::skill_proficiency_enum END);
        ALTER TABLE user_skills ALTER COLUMN proficiency_level SET DEFAULT 'beginner';
        RAISE NOTICE 'user_skills.proficiency_level -> skill_proficiency_enum';
    END IF;
EXCEPTION WHEN others THEN RAISE WARNING 'user_skills.proficiency_level: %', SQLERRM; END $$;

DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema = 'public' AND table_name = 'applications'
                 AND column_name = 'status' AND data_type = 'USER-DEFINED'
                 AND udt_name <> 'application_status_enum') THEN
        ALTER TABLE applications ALTER COLUMN status DROP DEFAULT;
        ALTER TABLE applications ALTER COLUMN status TYPE application_status_enum
            USING (CASE WHEN status::text IN ('pending', 'reviewed', 'accepted', 'rejected', 'withdrawn')
                        THEN status::text::application_status_enum ELSE 'pending'::application_status_enum END);
        ALTER TABLE applications ALTER COLUMN status SET DEFAULT 'pending';
        RAISE NOTICE 'applications.status -> application_status_enum';
    END IF;
EXCEPTION WHEN others THEN RAISE WARNING 'applications.status: %', SQLERRM; END $$;

-- ==========================================================================
-- B1. Cột id uuid PK NOT NULL thiếu DEFAULT -> SET DEFAULT uuid_generate_v4()
-- ==========================================================================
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

-- ==========================================================================
-- B2. created_at / updated_at (timestamptz) NOT NULL thiếu DEFAULT -> NOW()
-- ==========================================================================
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

-- ==========================================================================
-- KIỂM CHỨNG sau khi chạy (tuỳ chọn, chạy riêng 2 câu dưới):
--   -- Phải trả đủ 5 dòng:
--   SELECT typname FROM pg_type WHERE typtype = 'e'
--     AND typname IN ('job_type_enum','job_status_enum','user_career_status_enum',
--                     'skill_proficiency_enum','application_status_enum');
--   -- Phải trả 0 dòng:
--   SELECT table_name, column_name FROM information_schema.columns
--    WHERE table_schema = 'public' AND column_default IS NULL AND is_nullable = 'NO'
--      AND (data_type = 'uuid'
--           OR (data_type = 'timestamp with time zone'
--               AND column_name IN ('created_at','updated_at')));
-- ==========================================================================
