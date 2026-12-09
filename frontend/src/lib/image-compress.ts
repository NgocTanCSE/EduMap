/**
 * Nén ảnh **phía trình duyệt** trước khi tải lên.
 *
 * Vì sao cần: ảnh đi qua Vercel BFF (`app/api/storage/upload`) trước khi tới
 * Render, mà Vercel Functions giới hạn body ~4.5 MB. Ảnh chụp từ điện thoại
 * thường 3–12 MB nên nếu không nén ở client, người dùng sẽ nhận 413 dù backend
 * cho phép 10 MB. Nén tại chỗ còn tiết kiệm băng thông và thời gian chờ.
 *
 * Quy tắc (đồng bộ với `backend/src/utils/image_compress.rs`):
 *  - Chỉ xử lý `image/*`; GIF (động) và SVG (vector) giữ nguyên.
 *  - Ảnh nhỏ hơn `minBytes` (mặc định 250 KB) giữ nguyên — nén lại có thể phình ra.
 *  - Resize giữ tỉ lệ, cạnh dài ≤ `maxEdge` (1600 px).
 *  - PNG giữ PNG (giữ alpha/chữ sắc nét); còn lại xuất JPEG.
 *  - Nếu bản nén lớn hơn bản gốc → trả bản gốc.
 *
 * Không bao giờ ném lỗi vì nén: mọi trường hợp không xử lý được đều trả `file`.
 */
/**
 * Giới hạn body của Vercel Functions là ~4.5 MB, nên đây là mức chặn thực tế
 * (backend cho phép 10 MB nhưng request đã bị Vercel cắt trước khi tới Render).
 * Ảnh được nén phía trình duyệt nên hiếm khi chạm ngưỡng này.
 */
export const MAX_UPLOAD_BYTES = 4 * 1024 * 1024;
/** Mức chấp nhận ở UI trước khi nén (ảnh điện thoại thường 5–15 MB). */
export const MAX_SOURCE_BYTES = 20 * 1024 * 1024;

export interface CompressOptions {
    maxEdge?: number;
    quality?: number;
    minBytes?: number;
    /** Ngưỡng mục tiêu; nếu vượt, hạ quality thêm (tối đa 3 lần thử). */
    targetBytes?: number;
}

const SKIP_TYPES = new Set(["image/gif", "image/svg+xml"]);

export async function compressImage(
    file: File,
    options: CompressOptions = {},
): Promise<File> {
    const maxEdge = options.maxEdge ?? 1600;
    const baseQuality = options.quality ?? 0.82;
    const minBytes = options.minBytes ?? 250 * 1024;
    const targetBytes = options.targetBytes ?? 2 * 1024 * 1024;

    if (typeof window === "undefined" || typeof document === "undefined") {
        return file;
    }
    if (!file.type.startsWith("image/") || SKIP_TYPES.has(file.type)) {
        return file;
    }
    if (file.size <= minBytes) {
        return file;
    }

    try {
        const bitmap = await loadBitmap(file);
        if (!bitmap) return file;

        const { width, height } = bitmap;
        const longest = Math.max(width, height);
        const scale = longest > maxEdge ? maxEdge / longest : 1;
        const targetW = Math.max(1, Math.round(width * scale));
        const targetH = Math.max(1, Math.round(height * scale));

        const canvas = document.createElement("canvas");
        canvas.width = targetW;
        canvas.height = targetH;
        const ctx = canvas.getContext("2d");
        if (!ctx) return file;

        // JPEG không có alpha → nền trắng thay vì đen.
        const keepPng = file.type === "image/png";
        if (!keepPng) {
            ctx.fillStyle = "#ffffff";
            ctx.fillRect(0, 0, targetW, targetH);
        }
        ctx.imageSmoothingEnabled = true;
        ctx.imageSmoothingQuality = "high";
        ctx.drawImage(bitmap as CanvasImageSource, 0, 0, targetW, targetH);
        if ("close" in bitmap && typeof bitmap.close === "function") {
            bitmap.close();
        }

        const mime = keepPng ? "image/png" : "image/jpeg";
        const ext = keepPng ? "png" : "jpg";

        let best: Blob | null = null;
        let quality = baseQuality;
        for (let attempt = 0; attempt < 3; attempt += 1) {
            const blob = await toBlob(canvas, mime, keepPng ? undefined : quality);
            if (!blob) break;
            if (!best || blob.size < best.size) best = blob;
            if (blob.size <= targetBytes) break;
            quality = Math.max(0.5, quality - 0.12);
        }
        if (!best || best.size >= file.size) {
            return file;
        }

        const name = renameExt(file.name || "image", ext);
        return new File([best], name, {
            type: mime,
            lastModified: Date.now(),
        });
    } catch {
        return file;
    }
}

function renameExt(name: string, ext: string): string {
    const dot = name.lastIndexOf(".");
    const stem = dot > 0 ? name.slice(0, dot) : name;
    return `${stem}.${ext}`;
}

function toBlob(canvas: HTMLCanvasElement, mime: string, quality?: number): Promise<Blob | null> {
    return new Promise((resolve) => {
        canvas.toBlob((blob) => resolve(blob), mime, quality);
    });
}

async function loadBitmap(file: File): Promise<ImageBitmap | HTMLImageElement | null> {
    if (typeof createImageBitmap === "function") {
        try {
            return await createImageBitmap(file);
        } catch {
            // Rơi về <img> bên dưới (Safari cũ / HEIC không hỗ trợ).
        }
    }
    const url = URL.createObjectURL(file);
    try {
        const img = await new Promise<HTMLImageElement | null>((resolve) => {
            const el = new Image();
            el.onload = () => resolve(el);
            el.onerror = () => resolve(null);
            el.src = url;
        });
        return img;
    } finally {
        URL.revokeObjectURL(url);
    }
}
