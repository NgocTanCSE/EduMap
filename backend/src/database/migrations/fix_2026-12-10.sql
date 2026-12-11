-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- EduMap — FIX NHỎ 2026-12-10 (idempotent, chạy lại vô hại)
--
-- Đây KHÔNG phải toàn bộ migration. Chỉ gồm các câu ĐÃ SỬA trong đợt gần đây,
-- đủ để production hết lỗi. Mọi câu đều bọc DO ... EXCEPTION nên chạy trên DB
-- đã có sẵn chỉ ra NOTICE/WARNING, không abort — dán cả file vào Supabase SQL
-- Editor chạy được ngay, không cần backup.
--
-- (Lỗi 42710 khi chạy all_migrations.sql là do BẢN CŨ của file đó không
--  idempotent — đã sửa trong repo. Bản chất nó là lỗi "file chạy lại", không
--  phải lỗi dữ liệu, nên file nhỏ này không cần câu nào cho 42710.)

-- --------------------------------------------------------------------------
-- 1. learning_materials.tags: jsonb -> text[] (khớp kiểu thật của production)
-- --------------------------------------------------------------------------
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema='public' AND table_name='learning_materials'
                 AND column_name='tags' AND data_type='jsonb') THEN
        ALTER TABLE learning_materials ADD COLUMN IF NOT EXISTS tags_tmp TEXT[];
        UPDATE learning_materials SET tags_tmp = CASE
            WHEN tags IS NULL THEN ARRAY[]::text[]
            WHEN jsonb_typeof(tags) = 'array'
                THEN (SELECT COALESCE(array_agg(e), ARRAY[]::text[]) FROM jsonb_array_elements_text(tags) e)
            ELSE ARRAY[tags #>> '{}']
        END;
        ALTER TABLE learning_materials DROP COLUMN tags;
        ALTER TABLE learning_materials RENAME COLUMN tags_tmp TO tags;
        ALTER TABLE learning_materials ALTER COLUMN tags SET DEFAULT '{}'::text[];
        ALTER TABLE learning_materials ALTER COLUMN tags SET NOT NULL;
        RAISE NOTICE 'learning_materials.tags: da chuyen sang text[]';
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'normalize learning_materials.tags: %', SQLERRM;
END $$;

-- --------------------------------------------------------------------------
-- 2. Sách cũ ghi type='book' (ngoài CHECK chk_learning_materials_type) -> 'ebook'
-- --------------------------------------------------------------------------
DO $$
BEGIN
    UPDATE learning_materials SET type = 'ebook' WHERE type = 'book';
EXCEPTION WHEN others THEN
    RAISE WARNING 'fix learning_materials.type: %', SQLERRM;
END $$;

-- --------------------------------------------------------------------------
-- 3. Unique index cho *_categories (để ON CONFLICT (name) trong seed chạy được)
-- --------------------------------------------------------------------------
DO $$
BEGIN
    CREATE UNIQUE INDEX IF NOT EXISTS uq_scholarship_categories_name
        ON scholarship_categories(name);
EXCEPTION WHEN others THEN
    RAISE WARNING 'uq_scholarship_categories_name: %', SQLERRM;
END $$;

DO $$
BEGIN
    CREATE UNIQUE INDEX IF NOT EXISTS uq_career_categories_name
        ON career_categories(name);
EXCEPTION WHEN others THEN
    RAISE WARNING 'uq_career_categories_name: %', SQLERRM;
END $$;

-- --------------------------------------------------------------------------
-- 4. Badge category ngoài CHECK chk_badges_category -> giá trị hợp lệ
-- --------------------------------------------------------------------------
DO $$
BEGIN
    UPDATE badges SET category = 'share'    WHERE category = 'contribution';
    UPDATE badges SET category = 'learning' WHERE category = 'library';
EXCEPTION WHEN others THEN
    RAISE WARNING 'fix badges.category: %', SQLERRM;
END $$;

-- --------------------------------------------------------------------------
-- 5. user_skills: unique index backing ON CONFLICT (user_id, skill_name)
-- --------------------------------------------------------------------------
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_indexes
        WHERE schemaname='public' AND tablename='user_skills'
          AND indexname='ux_user_skills_user_skill'
    ) THEN
        BEGIN
            CREATE UNIQUE INDEX ux_user_skills_user_skill
                ON user_skills (user_id, skill_name);
        EXCEPTION WHEN others THEN
            RAISE WARNING 'ux_user_skills_user_skill skipped: %', SQLERRM;
        END;
    END IF;
END $$;

-- --------------------------------------------------------------------------
-- 6. post_likes: like một lần/người + trigger đồng bộ posts.like_count
-- --------------------------------------------------------------------------
DO $$
BEGIN
    IF to_regclass('public.posts') IS NULL OR to_regclass('public.users') IS NULL THEN
        RAISE WARNING 'post_likes: posts/users chưa tồn tại — bỏ qua';
        RETURN;
    END IF;

    CREATE TABLE IF NOT EXISTS post_likes (
        id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
        user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        post_id UUID NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
        created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
        CONSTRAINT uq_post_likes_user_post UNIQUE (user_id, post_id)
    );

    CREATE INDEX IF NOT EXISTS idx_post_likes_post ON post_likes(post_id);
    CREATE INDEX IF NOT EXISTS idx_post_likes_user ON post_likes(user_id);

    CREATE OR REPLACE FUNCTION sync_post_like_count() RETURNS TRIGGER AS $fn$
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
    $fn$ LANGUAGE plpgsql;

    DROP TRIGGER IF EXISTS trg_post_likes_sync ON post_likes;
    CREATE TRIGGER trg_post_likes_sync
        AFTER INSERT OR DELETE ON post_likes
        FOR EACH ROW EXECUTE FUNCTION sync_post_like_count();

    RAISE NOTICE 'post_likes: bảng + trigger sẵn sàng';
EXCEPTION WHEN others THEN
    RAISE WARNING 'post_likes setup: %', SQLERRM;
END $$;

-- --------------------------------------------------------------------------
-- 7. bookings: khôi phục 4 cột payment bị mất trên production
--    (/api/mentoring/me/bookings từng 500 column b.payment_status does not exist)
-- --------------------------------------------------------------------------
DO $$
BEGIN
    IF to_regclass('public.bookings') IS NOT NULL THEN
        ALTER TABLE bookings ADD COLUMN IF NOT EXISTS "payment_status" VARCHAR(50) DEFAULT 'pending';
        ALTER TABLE bookings ADD COLUMN IF NOT EXISTS "amount" DECIMAL(10,2) DEFAULT 0;
        ALTER TABLE bookings ADD COLUMN IF NOT EXISTS "transaction_id" VARCHAR(255);
        ALTER TABLE bookings ADD COLUMN IF NOT EXISTS "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP;
        RAISE NOTICE 'bookings: payment columns sẵn sàng';
    END IF;
EXCEPTION WHEN others THEN
    RAISE WARNING 'bookings payment columns: %', SQLERRM;
END $$;

-- ==========================================================================
-- Kiểm chứng nhanh sau khi chạy (tuỳ chọn):
--   SELECT data_type FROM information_schema.columns
--    WHERE table_name='learning_materials' AND column_name='tags';        -- ARRAY
--   SELECT count(*) FROM learning_materials WHERE type='book';            -- 0
--   SELECT proname FROM pg_proc WHERE proname='sync_post_like_count';     -- 1 dòng
-- ==========================================================================
