-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- Bảng lịch đặt thiết bị STEM — trước đây `book_lab` chỉ giữ lịch trong bộ nhớ
-- (`BOOKING_STORE`), nên container Render free tier restart là mất sạch, không
-- ai xem lại được và chủ lab không biết ai đặt.
-- Idempotent: chạy lại nhiều lần vô hại. Chạy tay trên Supabase trước khi
-- deploy code dùng bảng này.
--
-- Kiểm chứng sau khi chạy:
--   SELECT COUNT(*) FROM stem_lab_bookings;
--   SELECT indexname FROM pg_indexes WHERE tablename = 'stem_lab_bookings';

CREATE TABLE IF NOT EXISTS stem_lab_bookings (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    lab_id UUID NOT NULL REFERENCES stem_labs(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    equipment_name TEXT NOT NULL,
    start_time TIMESTAMP WITH TIME ZONE NOT NULL,
    end_time TIMESTAMP WITH TIME ZONE NOT NULL,
    status VARCHAR(50) NOT NULL DEFAULT 'pending', -- pending/confirmed/cancelled/completed
    note TEXT,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_stem_lab_bookings_lab_start
    ON stem_lab_bookings(lab_id, start_time);
CREATE INDEX IF NOT EXISTS idx_stem_lab_bookings_user
    ON stem_lab_bookings(user_id);
CREATE INDEX IF NOT EXISTS idx_stem_lab_bookings_status
    ON stem_lab_bookings(status);

-- Production drift an toàn (§34.2/§41): một số bảng được tạo từ đường khác nên
-- `id` có thể thiếu DEFAULT. Bổ sung nếu thiếu (chỉ khi cột là uuid).
DO $$
BEGIN
    ALTER TABLE stem_lab_bookings ALTER COLUMN id SET DEFAULT uuid_generate_v4();
EXCEPTION WHEN others THEN
    RAISE WARNING 'stem_lab_bookings.id default: %', SQLERRM;
END $$;
