-- SPDX-License-Identifier: Apache-2.0
-- Copyright 2026 NgocTanCSE and contributors
--
-- Licensed under the Apache License, Version 2.0; see LICENSE.

-- ============================================================================
-- EduMap — Đội thi hackathon: chủ cuộc thi + lời mời thành viên
--
-- Hai lỗi nghiệp vụ trước đây:
--   1. `hackathons` không có cột chủ sở hữu, nên endpoint chấm điểm
--      (`POST /api/hackathons/teams/{id}/judge`) chỉ kiểm "đã đăng nhập" —
--      bất kỳ học sinh nào cũng chấm điểm được. Thêm `organizer_id` để giới hạn
--      quyền chấm cho ban tổ chức cuộc thi.
--   2. Đăng ký đội bắt 2–4 email đồng đội **phải có tài khoản**; trên DB mới
--      không ai có tài khoản nên đăng ký luôn thất bại. Thêm bảng
--      `hackathon_team_invites` để email chưa có tài khoản được lưu thành lời mời.
--
-- Idempotent + bọc DO … EXCEPTION (production đã lệch schema.sql — AGENTS §41).
-- ============================================================================

DO $$
BEGIN
    ALTER TABLE hackathons ADD COLUMN IF NOT EXISTS organizer_id UUID REFERENCES users(id) ON DELETE SET NULL;
    CREATE INDEX IF NOT EXISTS idx_hackathons_organizer ON hackathons(organizer_id);
    RAISE NOTICE 'hackathons: cột organizer_id sẵn sàng';
EXCEPTION WHEN others THEN
    RAISE WARNING 'hackathons organizer_id: %', SQLERRM;
END $$;

DO $$
BEGIN
    CREATE TABLE IF NOT EXISTS hackathon_team_invites (
        id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
        team_id UUID NOT NULL REFERENCES hackathon_teams(id) ON DELETE CASCADE,
        email VARCHAR(254) NOT NULL,
        status VARCHAR(50) NOT NULL DEFAULT 'pending',
        created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
        UNIQUE (team_id, email)
    );
    CREATE INDEX IF NOT EXISTS idx_hackathon_team_invites_team
        ON hackathon_team_invites(team_id);
    CREATE INDEX IF NOT EXISTS idx_hackathon_team_invites_email
        ON hackathon_team_invites(lower(email));
    RAISE NOTICE 'hackathon_team_invites: bảng sẵn sàng';
EXCEPTION WHEN others THEN
    RAISE WARNING 'hackathon_team_invites: %', SQLERRM;
END $$;
