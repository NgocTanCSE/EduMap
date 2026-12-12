// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

export type RoleStatIcon =
    | "book"
    | "users"
    | "award"
    | "shield"
    | "calendar"
    | "map"
    | "sparkles"
    | "heart";

export type RoleStat = {
    key: string;
    label: string;
    subtext: string;
    icon: RoleStatIcon;
};

export type RolePanel = {
    id: string;
    title: string;
    subtitle: string;
    emptyText: string;
    href: string;
    hrefLabel: string;
};

export type RoleQuickAction = {
    label: string;
    href: string;
    icon: RoleStatIcon;
};

export type RoleDashboardConfig = {
    role: string;
    title: string;
    subtitle: string;
    primaryCta: { label: string; href: string };
    secondaryCta?: { label: string; href: string };
    stats: RoleStat[];
    panels: RolePanel[];
    quickActions?: RoleQuickAction[];
};

export type RoleDashboardUser = {
    id?: string;
    fullName?: string;
    email?: string;
    role?: string;
};

export type RoleDashboardPanelItem = {
    id: string;
    title: string;
    sub?: string;
};

export type RoleDashboardData = {
    stats: Record<string, number>;
    panels: Record<string, RoleDashboardPanelItem[]>;
};

export const EMPTY_ROLE_DASHBOARD_DATA: RoleDashboardData = {
    stats: {},
    panels: {},
};

const STUDENT: RoleDashboardConfig = {
    role: "student",
    title: "Bảng điều khiển của bạn",
    subtitle:
        "Theo dõi tiến trình học tập, học liệu đã xem và các cơ hội tại Biên Hòa, Đồng Nai.",
    primaryCta: { label: "Khám phá bản đồ", href: "/map" },
    secondaryCta: { label: "Việc làm & Lộ trình", href: "/career" },
    stats: [
        { key: "learning_materials", label: "Học liệu đã xem", subtext: "Tài liệu & đề tài", icon: "book" },
        { key: "skills_mastered", label: "Kỹ năng rèn luyện", subtext: "Năng lực cốt lõi", icon: "award" },
        { key: "community_contributions", label: "Đóng góp cộng đồng", subtext: "Bài viết & trao đổi", icon: "users" },
        { key: "certificates_earned", label: "Chứng chỉ đạt được", subtext: "Chứng nhận STEM/AI", icon: "shield" },
    ],
    panels: [
        {
            id: "mentoring",
            title: "Buổi mentoring sắp tới",
            subtitle: "Lịch hẹn với giảng viên, mentor",
            emptyText: "Chưa có buổi mentoring nào.",
            href: "/mentor",
            hrefLabel: "Xem lịch",
        },
        {
            id: "insight",
            title: "Gợi ý học tập hôm nay",
            subtitle: "Hỏi trợ lý AI về lộ trình của bạn",
            emptyText: "Chưa có gợi ý nào.",
            href: "/ai-chat",
            hrefLabel: "Mở trợ lý AI",
        },
    ],
};

const TEACHER: RoleDashboardConfig = {
    role: "teacher",
    title: "Bảng điều khiển Giảng viên",
    subtitle: "Quản lý học liệu, buổi mentoring và học viên của bạn.",
    primaryCta: { label: "Tạo tài liệu", href: "/library" },
    secondaryCta: { label: "Lịch mentoring", href: "/mentor" },
    quickActions: [
        { label: "Đăng học liệu", href: "/teacher?tab=materials", icon: "book" },
        { label: "Lịch mentoring", href: "/teacher?tab=mentoring", icon: "calendar" },
        { label: "Xem hồ sơ công khai", href: "/mentor", icon: "users" },
    ],
    stats: [
        { key: "materials", label: "Tài liệu đã tạo", subtext: "Học liệu trong thư viện", icon: "book" },
        { key: "mentoring_sessions", label: "Buổi mentoring", subtext: "Lịch hẹn đã đặt", icon: "calendar" },
        { key: "students", label: "Học viên", subtext: "Học viên đã đặt lịch", icon: "users" },
        { key: "certificates", label: "Chứng chỉ cấp", subtext: "Chứng chỉ trong hồ sơ", icon: "award" },
    ],
    panels: [
        {
            id: "mentoring",
            title: "Buổi mentoring sắp tới",
            subtitle: "Lịch hẹn gần nhất của bạn",
            emptyText: "Chưa có buổi mentoring nào.",
            href: "/mentor",
            hrefLabel: "Xem lịch",
        },
        {
            id: "materials",
            title: "Học liệu của tôi",
            subtitle: "Tài liệu đang chia sẻ trong thư viện",
            emptyText: "Chưa có học liệu nào.",
            href: "/library",
            hrefLabel: "Mở thư viện",
        },
    ],
};

const SCHOOL: RoleDashboardConfig = {
    role: "school",
    title: "Bảng điều khiển Nhà trường",
    subtitle: "Theo dõi học bổng, sự kiện và dữ liệu tuyển sinh.",
    primaryCta: { label: "Quản lý học bổng", href: "/scholarships" },
    secondaryCta: { label: "Sự kiện", href: "/events" },
    quickActions: [
        { label: "Tạo học bổng", href: "/school?tab=scholarships", icon: "award" },
        { label: "Tạo sự kiện", href: "/school?tab=events", icon: "calendar" },
        { label: "Trang học bổng công khai", href: "/scholarships", icon: "book" },
    ],
    stats: [
        { key: "scholarships", label: "Học bổng đang mở", subtext: "Học bổng trong hệ thống", icon: "award" },
        { key: "events", label: "Sự kiện", subtext: "Sự kiện đã đăng", icon: "calendar" },
        { key: "map_points", label: "Điểm giáo dục", subtext: "Trường, thư viện, lab trên bản đồ", icon: "map" },
        { key: "admissions", label: "Tin tuyển sinh", subtext: "Chương trình quốc tế & du học", icon: "book" },
    ],
    panels: [
        {
            id: "scholarships",
            title: "Học bổng đang mở",
            subtitle: "Danh sách học bổng mới nhất",
            emptyText: "Chưa có học bổng đang mở.",
            href: "/scholarships",
            hrefLabel: "Xem học bổng",
        },
        {
            id: "events",
            title: "Sự kiện sắp tới",
            subtitle: "Sự kiện sắp diễn ra tại trường",
            emptyText: "Chưa có sự kiện sắp tới.",
            href: "/events",
            hrefLabel: "Xem sự kiện",
        },
    ],
};

const SPONSOR: RoleDashboardConfig = {
    role: "sponsor",
    title: "Bảng điều khiển Nhà tài trợ",
    subtitle: "Kết nối nhu cầu với nguồn lực và theo dõi tác động.",
    primaryCta: { label: "ImpactMatch", href: "/impact-match" },
    secondaryCta: { label: "Chiến dịch", href: "/map?tool=donate" },
    quickActions: [
        { label: "Đăng nhu cầu", href: "/sponsor", icon: "heart" },
        { label: "Ghép nối AI", href: "/impact-match", icon: "sparkles" },
        { label: "Chiến dịch quyên góp", href: "/donate", icon: "award" },
    ],
    stats: [
        { key: "needs", label: "Nhu cầu tài trợ", subtext: "Nhu cầu đang mở", icon: "heart" },
        { key: "matches", label: "Đã ghép đối tác", subtext: "Cặp ghép từ AI", icon: "users" },
        { key: "campaigns", label: "Chiến dịch", subtext: "Chiến dịch quyên góp", icon: "calendar" },
        { key: "impact", label: "Tác động", subtext: "Điểm tác động Đồng Nai", icon: "sparkles" },
    ],
    panels: [
        {
            id: "needs",
            title: "Nhu cầu phù hợp",
            subtitle: "Nhu cầu có thể tài trợ",
            emptyText: "Chưa có nhu cầu được ghép.",
            href: "/impact-match",
            hrefLabel: "Mở ImpactMatch",
        },
        {
            id: "campaigns",
            title: "Chiến dịch quyên góp",
            subtitle: "Tiến độ các chiến dịch đang chạy",
            emptyText: "Chưa có chiến dịch nào.",
            href: "/map?tool=donate",
            hrefLabel: "Xem chiến dịch",
        },
    ],
};

const MODERATOR: RoleDashboardConfig = {
    role: "moderator",
    title: "Bảng điều khiển Kiểm duyệt",
    subtitle: "Duyệt nội dung và xử lý báo cáo cộng đồng.",
    primaryCta: { label: "Duyệt nội dung", href: "/admin/dashboard" },
    secondaryCta: { label: "Cộng đồng", href: "/community" },
    quickActions: [
        { label: "Duyệt nội dung", href: "/admin/content", icon: "shield" },
        { label: "Quản lý người dùng", href: "/admin/users", icon: "users" },
        { label: "Cộng đồng", href: "/community", icon: "map" },
    ],
    stats: [
        { key: "pending", label: "Nội dung chờ duyệt", subtext: "Sự kiện, chiến dịch, học bổng", icon: "shield" },
        { key: "reports", label: "Báo cáo", subtext: "Nhật ký hoạt động hệ thống", icon: "shield" },
        { key: "posts", label: "Bài viết", subtext: "Bài viết cộng đồng", icon: "book" },
        { key: "comments", label: "Bình luận", subtext: "Trên bài viết gần đây", icon: "users" },
    ],
    panels: [
        {
            id: "pending",
            title: "Hàng chờ duyệt",
            subtitle: "Nội dung đang chờ kiểm duyệt",
            emptyText: "Không có nội dung chờ duyệt.",
            href: "/admin/dashboard",
            hrefLabel: "Mở quản trị",
        },
        {
            id: "community",
            title: "Cộng đồng",
            subtitle: "Bài viết mới nhất cần theo dõi",
            emptyText: "Chưa có bài viết mới.",
            href: "/community",
            hrefLabel: "Xem cộng đồng",
        },
    ],
};

const ADMIN: RoleDashboardConfig = {
    role: "admin",
    title: "Bảng điều khiển Quản trị",
    subtitle: "Toàn cảnh hệ thống và quản lý người dùng.",
    primaryCta: { label: "Quản trị hệ thống", href: "/admin/dashboard" },
    secondaryCta: { label: "Người dùng", href: "/admin/users" },
    quickActions: [
        { label: "Người dùng", href: "/admin/users", icon: "users" },
        { label: "Thống kê", href: "/admin/analytics", icon: "book" },
        { label: "Duyệt nội dung", href: "/admin/content", icon: "shield" },
    ],
    stats: [
        { key: "users", label: "Người dùng", subtext: "Tài khoản trong hệ thống", icon: "users" },
        { key: "events", label: "Sự kiện", subtext: "Sự kiện sắp diễn ra", icon: "calendar" },
        { key: "scholarships", label: "Học bổng", subtext: "Học bổng trong hệ thống", icon: "award" },
        { key: "posts", label: "Bài viết", subtext: "Bài viết cộng đồng", icon: "book" },
    ],
    panels: [
        {
            id: "users",
            title: "Người dùng mới",
            subtitle: "Tài khoản tạo gần đây",
            emptyText: "Chưa có người dùng.",
            href: "/admin/users",
            hrefLabel: "Quản lý người dùng",
        },
        {
            id: "quality",
            title: "Chất lượng dữ liệu",
            subtitle: "Điểm dữ liệu cần kiểm tra",
            emptyText: "Chưa có báo cáo.",
            href: "/admin/data-quality",
            hrefLabel: "Mở báo cáo",
        },
    ],
};

export const ROLE_DASHBOARDS: Record<string, RoleDashboardConfig> = {
    student: STUDENT,
    teacher: TEACHER,
    school: SCHOOL,
    sponsor: SPONSOR,
    moderator: MODERATOR,
    admin: ADMIN,
};

// Legacy role names are no longer in the DB enum (AGENTS.md §37), but old
// tokens/localStorage rows may still carry them; map them so the dashboard never
// falls back to the student view for a school/teacher account.
const ROLE_ALIASES: Record<string, string> = {
    school_rep: "school",
    university_rep: "school",
    business_partner: "school",
    mentor: "teacher",
    super_admin: "admin",
    guest: "student",
    volunteer: "student",
};

export function getRoleDashboard(role?: string): RoleDashboardConfig {
    const key = (role ?? "").trim().toLowerCase();
    const resolved = ROLE_ALIASES[key] ?? key;
    return ROLE_DASHBOARDS[resolved] ?? STUDENT;
}
