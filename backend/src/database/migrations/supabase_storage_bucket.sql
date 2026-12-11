-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- ============================================================================
-- Supabase Storage — bucket `edumap-media` cho ảnh/tệp người dùng tải lên
-- ============================================================================
-- Render free tier xoá toàn bộ đĩa khi container restart (AGENTS §1), nên
-- `STORAGE_DIR=/app/uploads` không giữ được file. Backend upload qua Storage
-- REST API (`storage.rs::SupabaseStorage`) bằng `service_role` key, rồi lưu
-- URL CDN công khai vào `user_files.file_url`.
--
-- Trigger `storage.objects` ghi provenance: người upload + thời điểm, để dọn
-- rác về sau (xem phần 3).
--
-- CHẠY MỘT LẦN trên Supabase → SQL Editor (project của EduMap).
-- Idempotent: chạy lại không lỗi.
--
-- Lưu ý: phần `storage.objects` thuộc schema `storage` do Supabase quản lý.
-- Nếu tài khoản SQL Editor không có quyền `storage`, hãy tạo bucket qua
-- Dashboard → Storage → New bucket → name `edumap-media`, tick "Public bucket".
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. Bucket công khai (ảnh hiển thị trực tiếp bằng URL CDN)
-- ---------------------------------------------------------------------------
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'edumap-media',
    'edumap-media',
    TRUE,
    10485760,  -- 10 MB, khớp MAX_UPLOAD_BYTES của backend
    ARRAY[
        'image/jpeg', 'image/png', 'image/webp', 'image/gif',
        'application/pdf', 'text/plain', 'application/json'
    ]
)
ON CONFLICT (id) DO UPDATE
   SET public = TRUE,
       file_size_limit = EXCLUDED.file_size_limit,
       allowed_mime_types = EXCLUDED.allowed_mime_types;

-- ---------------------------------------------------------------------------
-- 2. Quyền đọc công khai cho object trong bucket này
--    Backend dùng service_role nên bỏ qua RLS khi ghi; người đọc chỉ cần SELECT.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "edumap_media_public_read" ON storage.objects;
CREATE POLICY "edumap_media_public_read"
    ON storage.objects FOR SELECT
    USING (bucket_id = 'edumap-media');

-- Không mở INSERT/UPDATE/DELETE cho anon — chỉ backend (service_role) được ghi.

-- ---------------------------------------------------------------------------
-- 3. Kiểm chứng
--    SELECT id, public FROM storage.buckets WHERE id = 'edumap-media';
--    SELECT count(*) FROM storage.objects WHERE bucket_id = 'edumap-media';
-- ============================================================================
