/**
 * Tách khối provenance khỏi mô tả do crawler sinh.
 *
 * Crawler nối thêm một đoạn vào cuối `description`:
 *
 *     "...mô tả thật.\n\nNguồn chính thức: https://x.vn · Kiểm chứng: 27/10/2026"
 *
 * Khối đó được thiết kế để **kiểm chứng dữ liệu**, không phải để đọc trong nội
 * dung. Hiển thị nguyên văn làm trang chi tiết hackathon / cơ hội / sự kiện có
 * một hàng chữ kỹ thuật thừa ở cuối bài (ảnh chủ repo 2026-12-09), và trùng với
 * link "Trang chính thức ↗" đã có sẵn từ trường `source_url`.
 *
 * Dùng ở nơi render mô tả: `descriptionBody()` + `descriptionSource()`. Dữ liệu
 * vẫn còn nguyên trong DB — chỉ phần hiển thị bị tách.
 */

const PROVENANCE_RE = /\s*Nguồn chính thức:\s*(\S+)\s*·\s*Kiểm chứng:\s*([^\n]+)/i;

/** Phần mô tả đọc được, đã bỏ khối nguồn + kiểm chứng. */
export function descriptionBody(raw?: string | null): string {
    if (!raw)
        return "";
    return raw.replace(/\s*Nguồn chính thức:[\s\S]*$/i, "").trim();
}

/** URL trong khối nguồn (nếu mô tả có), fallback về `sourceUrl` của bản ghi. */
export function descriptionSource(raw?: string | null, fallback?: string | null): string | undefined {
    const fromRaw = raw?.match(PROVENANCE_RE)?.[1];
    const url = fromRaw || fallback || "";
    return /^https?:\/\//i.test(url) ? url : undefined;
}

/** Ngày kiểm chứng dạng đọc được ("27/10/2026"), hoặc undefined. */
export function descriptionVerifiedAt(raw?: string | null): string | undefined {
    const value = raw?.match(PROVENANCE_RE)?.[2]?.trim();
    return value || undefined;
}

/**
 * Nhãn "còn N ngày" cho ngày bắt đầu sự kiện.
 *
 * Trước đây thẻ ở `/events` gắn badge `status === 'active' ? 'SẮP DIỄN RA' :
 * 'ĐÃ KẾT THÚC'`, nên sự kiện `upcoming` (giá trị mặc định của backend) bị ghi
 * "ĐÃ KẾT THÚC". Nhãn tính từ ngày thật thì không phụ thuộc chuỗi status.
 */
export function daysUntilLabel(startDate?: string | null): string | undefined {
    if (!startDate)
        return undefined;
    const start = new Date(startDate);
    if (Number.isNaN(start.getTime()))
        return undefined;
    const today = new Date();
    today.setHours(0, 0, 0, 0);
    start.setHours(0, 0, 0, 0);
    const days = Math.round((start.getTime() - today.getTime()) / 86_400_000);
    if (days < 0)
        return "Đã diễn ra";
    if (days === 0)
        return "Diễn ra hôm nay";
    if (days === 1)
        return "Diễn ra ngày mai";
    return `Còn ${days} ngày`;
}
