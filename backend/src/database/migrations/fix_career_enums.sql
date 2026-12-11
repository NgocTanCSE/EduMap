-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- ==========================================================================
-- EduMap — FIX enum types thiếu trên production (drift). Idempotent.
-- Ngày: 2026-12-10
--
-- Triệu chứng (500 khi ghi):
--   POST /api/career/user-skills      -> type "skill_proficiency_enum" does not exist
--   POST /api/career/user-careers     -> type "user_career_status_enum" does not exist
--   POST /api/career/applications     -> type "application_status_enum" does not exist
--   POST /api/career/jobs (staff)     -> type "job_type_enum" does not exist
--
-- Nguyên nhân: schema.sql khai 5 enum cho module nghề nghiệp, nhưng production
-- được tạo bằng đường khác nên THIẾU các type này. Rust bind $n::<enum> nên
-- bắt buộc phải có type. (user_role_enum đã được tạo ở consolidate_user_roles.)
--
-- File CHỈ tạo type, KHÔNG đổi kiểu cột trong trường hợp phổ biến:
--   - Cột text / varchar nhận giá trị enum bình thường (Postgres có assignment
--     cast enum -> text) nên không cần convert.
--   - Nếu cột đang là MỘT ENUM KHÁC (USER-DEFINED, udt_name khác) thì chuyển
--     sang type đúng; mọi giá trị lạ quy về giá trị mặc định.
--
-- Mọi câu bọc DO ... EXCEPTION nên chạy lại vô hại; dán cả file vào Supabase
-- SQL Editor là xong (không cần backup).
-- ==========================================================================

-- --------------------------------------------------------------------------
-- 1. Tạo 5 enum type (bỏ qua nếu đã tồn tại)
-- --------------------------------------------------------------------------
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

-- --------------------------------------------------------------------------
-- 2. Chỉ chuyển cột khi nó đang là MỘT ENUM KHÁC (không đụng cột text/varchar
--    vì chúng đã nhận enum bình thường).
-- --------------------------------------------------------------------------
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
-- Kiểm chứng nhanh sau khi chạy (tuỳ chọn):
--   SELECT typname FROM pg_type WHERE typtype='e'
--     AND typname IN ('job_type_enum','job_status_enum','user_career_status_enum',
--                     'skill_proficiency_enum','application_status_enum');      -- 5 dòng
-- ==========================================================================
