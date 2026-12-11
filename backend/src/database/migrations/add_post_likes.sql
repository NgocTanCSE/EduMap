-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- ============================================================================
-- post_likes — mỗi người chỉ thích một bài một lần
-- ============================================================================
-- Trước đây `POST /api/community/posts/{id}/like` chạy
-- `UPDATE posts SET like_count = like_count + 1` vô điều kiện: bấm 10 lần là
-- 10 lượt thích từ cùng một người, và không có đường bỏ thích. Không có bảng
-- nào ghi ai đã thích bài nào nên không thể sửa ở tầng ứng dụng.
--
-- Bảng này lưu (user_id, post_id) duy nhất; `posts.like_count` trở thành giá
-- trị dẫn xuất được đồng bộ bằng trigger để mọi chỗ đọc `like_count` cũ
-- (feed, chi tiết bài, bookmark summary) vẫn đúng mà không phải đổi query.
--
-- Idempotent: chạy lại nhiều lần không lỗi, không nhân đôi dữ liệu.

CREATE TABLE IF NOT EXISTS post_likes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    post_id UUID NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_post_likes_user_post UNIQUE (user_id, post_id)
);

CREATE INDEX IF NOT EXISTS idx_post_likes_post ON post_likes(post_id);
CREATE INDEX IF NOT EXISTS idx_post_likes_user ON post_likes(user_id);

-- `posts.id` là uuid; so sánh với text bind phải cast (AGENTS §24).

-- ---------------------------------------------------------------------------
-- 1. Backfill: mọi like_count hiện có là số đếm không có chủ. Không thể tái
--    tạo "ai đã thích", nên chỉ giữ nguyên like_count cũ và bắt đầu đếm thật từ
--    đây. Nhưng nếu like_count đã bị bơm (bấm lặp), hạ về số like thật = 0 vì
--    không có bằng chứng. Chọn: giữ nguyên (không phá số liệu đang hiển thị),
--    trigger chỉ cộng/trừ phần chênh từ nay về sau.
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- 2. Trigger đồng bộ posts.like_count
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION sync_post_like_count() RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        UPDATE posts SET like_count = GREATEST(COALESCE(like_count, 0) + 1, 0)
         WHERE id = NEW.post_id;
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' THEN
        UPDATE posts SET like_count = GREATEST(COALESCE(like_count, 0) - 1, 0)
         WHERE id = OLD.post_id;
        RETURN OLD;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_post_likes_sync ON post_likes;
CREATE TRIGGER trg_post_likes_sync
    AFTER INSERT OR DELETE ON post_likes
    FOR EACH ROW EXECUTE FUNCTION sync_post_like_count();

-- ---------------------------------------------------------------------------
-- 3. Kiểm chứng (chạy tay nếu cần):
--    SELECT count(*) FROM post_likes;             -- số like thật đã ghi
--    SELECT p.title, p.like_count FROM posts p
--      WHERE p.id IN (SELECT DISTINCT post_id FROM post_likes);
-- ============================================================================
