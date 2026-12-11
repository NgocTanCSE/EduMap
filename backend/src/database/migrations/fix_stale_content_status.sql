-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- Chạy thủ công trên Supabase/Postgres production. Idempotent.
--
-- Sửa dữ liệu bẩn còn tồn đọng sau khi code đã xử lý đúng:
--  1. Events quá hạn nhưng vẫn status='active' → 'ended'.
--     (Fe chỉ là bản trình bày; DB cần đúng trạng thái để truy vấn/liệt kê.)
--  2. Education stats không nguồn: script riêng xử lý —
--     xem backend/src/database/migrations/cleanup_synthetic_education_stats.sql
--     (KHÔNG lặp lại ở đây để tránh nhân bản logic xoá).
--  3. Wifi "Chưa rõ" (is_free NULL): không đụng DB — frontend đã render
--     trạng thái "Chưa rõ" riêng, không suy diễn thành "Trả tiền".
--
-- Idempotent: chạy lại nhiều lần không lỗi, không đổi thêm dòng nào
-- (điều kiện WHERE chỉ khớp đúng các dòng còn ở trạng thái sai).

UPDATE events
SET status = 'ended',
    updated_at = NOW()
WHERE status = 'active'
  AND end_date < NOW();
