-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- Gộp role 12 → 6 (EduMap, 2026-12-03). Idempotent — chạy lại không lỗi.
--
-- ⚠️  RỦI RO CAO — ĐỌC TRƯỚC KHI CHẠY:
--   1. BẮT BUỘC backup: pg_dump -Fc <db> > edumap_before_roles.dump
--   2. Chạy trên staging/replica trước, đếm user mỗi role trước/sau.
--   3. Không rollback hoàn toàn được (map nhiều→một) — xem file
--      consolidate_user_roles_rollback.sql.
--
-- Map: super_admin→admin, admin→admin, moderator→moderator,
--      school_rep/university_rep/business_partner→school,
--      teacher/mentor→teacher, student/guest/volunteer→student,
--      sponsor→sponsor.
--
-- Enum Postgres không xoá được giá trị → tạo enum mới rồi đổi type.

BEGIN;

-- 0. Đếm trước khi đổi (lưu vào bảng tạm để so sánh nếu cần).
CREATE TEMP TABLE IF NOT EXISTS _roles_before ON COMMIT DROP AS
SELECT role::text AS role, COUNT(*) AS n FROM users GROUP BY role;

-- 1. Tạo enum mới nếu chưa có.
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'user_role_enum_v2') THEN
        CREATE TYPE user_role_enum_v2 AS ENUM (
            'admin', 'moderator', 'school', 'teacher', 'student', 'sponsor'
        );
        RAISE NOTICE 'created user_role_enum_v2';
    ELSE
        RAISE NOTICE 'user_role_enum_v2 already exists — reusing';
    END IF;
END $$;

-- 2. Bỏ DEFAULT trước khi đổi kiểu cột.
ALTER TABLE users ALTER COLUMN role DROP DEFAULT;

-- 3. Đổi kiểu + map giá trị cũ sang 6 role mới.
ALTER TABLE users
    ALTER COLUMN role TYPE user_role_enum_v2
    USING (
        CASE role::text
            WHEN 'super_admin'      THEN 'admin'
            WHEN 'admin'            THEN 'admin'
            WHEN 'moderator'        THEN 'moderator'
            WHEN 'school_rep'       THEN 'school'
            WHEN 'university_rep'   THEN 'school'
            WHEN 'business_partner' THEN 'school'
            WHEN 'teacher'          THEN 'teacher'
            WHEN 'mentor'           THEN 'teacher'
            WHEN 'student'          THEN 'student'
            WHEN 'guest'            THEN 'student'
            WHEN 'volunteer'        THEN 'student'
            WHEN 'sponsor'          THEN 'sponsor'
            ELSE 'student'
        END
    )::user_role_enum_v2;

-- 4. Đặt lại DEFAULT.
ALTER TABLE users ALTER COLUMN role SET DEFAULT 'student'::user_role_enum_v2;

-- 5. Đổi tên: enum cũ → _old, enum mới → tên chuẩn.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_type WHERE typname = 'user_role_enum') THEN
        ALTER TYPE user_role_enum RENAME TO user_role_enum_old;
    END IF;
END $$;
ALTER TYPE user_role_enum_v2 RENAME TO user_role_enum;

-- 6. Bỏ enum cũ (chỉ còn users.role dùng enum, đã chuyển xong).
--    Nếu còn cột/bảng khác tham chiếu, DROP sẽ fail và transaction rollback —
--    đó là hành vi an toàn mong muốn.
DROP TYPE IF EXISTS user_role_enum_old;

COMMIT;

-- 7. Kiểm chứng sau chạy.
-- SELECT role, COUNT(*) FROM users GROUP BY role ORDER BY 2 DESC;
--   Tổng phải bằng tổng trước (bảng _roles_before đã drop cùng transaction —
--   ghi lại kết quả từ bước 0 trước khi COMMIT nếu cần so sánh).
--
-- Enum còn lại phải đúng 6 giá trị:
-- SELECT enumlabel FROM pg_enum e JOIN pg_type t ON t.oid = e.enumtypid
--   WHERE t.typname = 'user_role_enum' ORDER BY e.enumsortorder;
