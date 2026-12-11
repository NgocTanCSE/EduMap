-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- Thêm trạng thái 'confirmed' vào ràng buộc donations.payment_status.
-- Idempotent. Chạy tay trên Supabase trước (hoặc sau) khi deploy code donate.rs.
--
-- Lý do: POST /api/donations ghi nhận quyên góp thủ công (không qua cổng thanh
-- toán), nên payment_status đúng ngữ nghĩa là 'confirmed'. Ràng buộc cũ
-- `chk_donations_payment_status` chỉ cho (pending/completed/failed/refunded).
-- Code donate.rs tự phát hiện: nếu ràng buộc đã có 'confirmed' thì ghi
-- 'confirmed', nếu chưa thì fallback 'completed' — nên migration này KHÔNG bắt
-- buộc phải chạy trước khi deploy, chỉ cần để trạng thái mang đúng nghĩa.

DO $$
BEGIN
    ALTER TABLE donations DROP CONSTRAINT IF EXISTS chk_donations_payment_status;
    ALTER TABLE donations ADD CONSTRAINT chk_donations_payment_status
        CHECK (payment_status IN ('pending', 'confirmed', 'completed', 'failed', 'refunded'));
EXCEPTION WHEN others THEN
    RAISE WARNING 'Không cập nhật được chk_donations_payment_status: %', SQLERRM;
END $$;

-- Kiểm chứng:
-- SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conname = 'chk_donations_payment_status';
