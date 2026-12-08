/**
 * Nhãn tiếng Việt cho các mã enum trả về từ DB/API.
 *
 * Trước đây nhiều trang render thẳng `opp.category`, `item.type`, `path.status`…
 * nên người dùng đọc được mã thô (`scholarship`, `open`, `upcoming`) hoặc mã kỹ
 * thuật nội bộ. Mọi trang nên đi qua đây thay vì in mã ra UI (§8 copy tiếng Việt).
 */

const OPPORTUNITY_TYPE_LABELS: Record<string, string> = {
    scholarship: "Học bổng",
    internship: "Thực tập",
    hackathon: "Cuộc thi",
    competition: "Cuộc thi",
    research: "Nghiên cứu",
    grant: "Quỹ tài trợ",
    sponsorship: "Tài trợ",
    volunteer: "Tình nguyện",
    course: "Khoá học",
    event: "Sự kiện",
    other: "Khác",
};

const STATUS_LABELS: Record<string, string> = {
    open: "Đang mở",
    active: "Đang hoạt động",
    approved: "Đã duyệt",
    published: "Đã công bố",
    pending: "Chờ duyệt",
    draft: "Bản nháp",
    upcoming: "Sắp diễn ra",
    ongoing: "Đang diễn ra",
    closed: "Đã đóng",
    ended: "Đã kết thúc",
    cancelled: "Đã huỷ",
    rejected: "Bị từ chối",
    matched: "Đã ghép",
    funded: "Đã tài trợ",
    completed: "Hoàn tất",
    verified: "Đã xác thực",
    available: "Sẵn có",
    reserved: "Đã giữ",
    accepted: "Chấp nhận",
    confirmed: "Đã xác nhận",
    said_no: "Từ chối",
    banned: "Bị khoá",
    suspended: "Tạm khoá",
    inactive: "Không hoạt động",
};

const ROLE_LABELS: Record<string, string> = {
    admin: "Quản trị viên",
    super_admin: "Quản trị viên cấp cao",
    moderator: "Kiểm duyệt viên",
    school: "Đại diện trường",
    school_rep: "Đại diện trường",
    university_rep: "Đại diện trường đại học",
    business_partner: "Đối tác doanh nghiệp",
    teacher: "Giảng viên",
    mentor: "Cố vấn",
    student: "Học sinh / Sinh viên",
    guest: "Khách",
    volunteer: "Tình nguyện viên",
    sponsor: "Nhà tài trợ",
    user: "Người dùng",
};

const MATERIAL_TYPE_LABELS: Record<string, string> = {
    book: "Sách",
    video: "Video",
    article: "Bài viết",
    document: "Tài liệu",
    slide: "Slide bài giảng",
    exercise: "Bài tập",
    exam: "Đề thi",
    other: "Khác",
};

const GRAPH_NODE_LABELS: Record<string, string> = {
    school: "Trường học",
    university: "Đại học",
    scholarship: "Học bổng",
    opportunity: "Cơ hội",
    career: "Nghề nghiệp",
    skill: "Kỹ năng",
    material: "Học liệu",
    internship: "Thực tập",
    organization: "Tổ chức",
    program: "Chương trình",
};

/** Tra nhãn theo bảng; không tìm thấy thì trả nguyên giá trị (không bịa). */
function lookup(table: Record<string, string>, code?: string | null): string {
    const key = (code || "").trim().toLowerCase();
    if (!key)
        return "—";
    return table[key] || code || "—";
}

export function opportunityTypeLabel(code?: string | null): string {
    return lookup(OPPORTUNITY_TYPE_LABELS, code);
}

export function statusLabel(code?: string | null): string {
    return lookup(STATUS_LABELS, code);
}

export function roleLabel(code?: string | null): string {
    return lookup(ROLE_LABELS, code);
}

export function materialTypeLabel(code?: string | null): string {
    return lookup(MATERIAL_TYPE_LABELS, code);
}

export function graphNodeLabel(code?: string | null): string {
    return lookup(GRAPH_NODE_LABELS, code);
}
