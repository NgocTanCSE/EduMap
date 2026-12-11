-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- Rollback gộp role 6 → 12 (EduMap, 2026-12-03).
--
-- ⚠️  KHÔNG KHÔI PHỤC ĐƯỢC DỮ LIỆU GỐC:
--     Map 12→6 đã gộp nhiều role vào một, nên không biết ai từng là
--     super_admin / mentor / guest / volunteer / university_rep / business_partner.
--     Script chỉ khôi phục *khung enum* 12 giá trị và map ngược 1↔1 an toàn:
--       admin→admin, moderator→moderator, school→school_rep,
--       teacher→teacher, student→student, sponsor→sponsor
--     Nếu cần khôi phục chính xác từng user → RESTORE từ pg_dump:
--       pg_restore -c -d <db> edumap_before_roles.dump
--     Ưu tiên restore dump hơn chạy script này.

BEGIN;

-- 1. Tạo lại enum 12 giá trị.
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'user_role_enum_back') THEN
        CREATE TYPE user_role_enum_back AS ENUM (
            'super_admin', 'admin', 'moderator', 'school_rep',
            'university_rep', 'business_partner', 'sponsor',
            'teacher', 'mentor', 'volunteer', 'student', 'guest'
        );
    END IF;
END $$;

-- 2. Bỏ default.
ALTER TABLE users ALTER COLUMN role DROP DEFAULT;

-- 3. Map ngược (mất thông tin — chỉ 1↔1 an toàn).
ALTER TABLE users
    ALTER COLUMN role TYPE user_role_enum_back
    USING (
        CASE role::text
            WHEN 'admin'     THEN 'admin'
            WHEN 'moderator' THEN 'moderator'
            WHEN 'school'    THEN 'school_rep'
            WHEN 'teacher'   THEN 'teacher'
            WHEN 'student'   THEN 'student'
            WHEN 'sponsor'   THEN 'sponsor'
            ELSE 'student'
        END
    )::user_role_enum_back;

-- 4. Đặt lại default.
ALTER TABLE users ALTER COLUMN role SET DEFAULT 'student'::user_role_enum_back;

-- 5. Đổi tên.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_type WHERE typname = 'user_role_enum') THEN
        ALTER TYPE user_role_enum RENAME TO user_role_enum_six;
    END IF;
END $$;
ALTER TYPE user_role_enum_back RENAME TO user_role_enum;

DROP TYPE IF EXISTS user_role_enum_six;

COMMIT;
