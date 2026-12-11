-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- Thêm owner_id cho scholarships để enforce ownership khi sửa/xoá.
-- Idempotent. Chạy tay trên Supabase trước khi deploy code dùng cột này.
--
-- Lý do: /school mở cho school_rep/university_rep/business_partner/teacher và
-- ensure_content_author cho phép họ tạo học bổng, nhưng trước đây KHÔNG có cột
-- nào ghi người tạo → bất kỳ role công bố nào cũng sửa/xoá được học bổng của
-- người khác. Cột này lưu user tạo để BE so sánh.

ALTER TABLE scholarships
    ADD COLUMN IF NOT EXISTS owner_id UUID REFERENCES users(id);

CREATE INDEX IF NOT EXISTS idx_scholarships_owner ON scholarships(owner_id);

-- Backfill: học bổng cũ không có người tạo → gán cho admin thấp nhất theo
-- created_at (chỉ chạy khi có user admin). Nếu không có admin, để NULL —
-- BE coi NULL là "chưa có chủ" và chỉ staff được sửa.
UPDATE scholarships s
SET owner_id = (
    SELECT u.id FROM users u
    WHERE u.role::text IN ('admin', 'super_admin') AND u.deleted_at IS NULL
    ORDER BY u.created_at ASC
    LIMIT 1
)
WHERE s.owner_id IS NULL;

-- Kiểm chứng:
-- SELECT COUNT(*) FILTER (WHERE owner_id IS NULL) AS chua_co_chu, COUNT(*) FROM scholarships;
