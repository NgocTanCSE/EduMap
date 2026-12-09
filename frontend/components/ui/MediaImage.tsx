"use client";
import * as React from "react";
import { cn } from "@/src/lib/utils";
import { avatarInitials, placeholderColors } from "@/src/lib/illustrations";

/**
 * Ảnh có fallback **vector** (SVG thuần, không phải ảnh raster hỏng).
 *
 * Trước đây các thẻ dùng `<img onError={...display:none}>` hoặc rơi về
 * `/images/default-content.svg`, nên khi ảnh lỗi/không có thì khung trắng hoặc
 * ảnh vỡ. Component này:
 *
 *  - `src` hợp lệ  → render `<img>`, lỗi thì chuyển sang fallback;
 *  - không có `src` → render SVG sinh từ tên (gradient + chữ cái đầu + icon
 *    theo `kind`), đúng khung tỉ lệ nên không nhảy layout;
 *  - `kind="avatar"` bo tròn, `kind="cover"` giữ bo góc.
 *
 * Màu lấy từ `placeholderColors` (bảng màu sẵn có) nên hợp palette 60/30/10.
 */
export type MediaKind = "cover" | "avatar" | "square";

export interface MediaImageProps {
    src?: string | null;
    alt: string;
    kind?: MediaKind;
    aspect?: string;
    className?: string;
    /** Hiện tên dưới chữ cái đầu (chỉ khung vuông/n gang). */
    showLabel?: boolean;
    /** Ký tự/emoji thay chữ cái đầu — để trống dùng chữ cái đầu của `alt`. */
    glyph?: string;
}

export default function MediaImage({ src, alt, kind = "cover", aspect = "16/10", className, showLabel = false, glyph, }: MediaImageProps) {
    const [failed, setFailed] = React.useState(false);
    React.useEffect(() => setFailed(false), [src]);

    const [from, to] = React.useMemo(() => placeholderColors(alt), [alt]);
    const initials = React.useMemo(() => (glyph || avatarInitials(alt)).slice(0, 3), [alt, glyph]);
    const isAvatar = kind === "avatar";

    if (src && !failed) {
        return (<img src={src} alt={alt} loading="lazy" onError={() => setFailed(true)} className={cn("h-full w-full object-cover", isAvatar ? "rounded-full" : "rounded-lg", className)} style={isAvatar ? undefined : { aspectRatio: aspect }}/>);
    }

    // Vector fallback: gradient 2 lớp + vòng sáng + monogram. Không dựa vào file
    // SVG bên ngoài nên không thể 404.
    return (<div role="img" aria-label={alt} className={cn("relative flex min-h-14 min-w-14 items-center justify-center overflow-hidden", isAvatar ? "rounded-full" : "rounded-lg", className)} style={{
            aspectRatio: isAvatar ? "1/1" : aspect,
            backgroundImage: `radial-gradient(circle at 20% 14%, rgba(255,255,255,0.18), transparent 44%), radial-gradient(circle at 82% 86%, rgba(0,0,0,0.22), transparent 48%), linear-gradient(135deg, ${from}, ${to})`,
        }}>
      <span aria-hidden="true" className="pointer-events-none absolute -right-8 -top-8 h-24 w-24 rounded-full border border-white/10"/>
      <span aria-hidden="true" className="pointer-events-none absolute -bottom-10 -left-6 h-24 w-24 rounded-full bg-white/5"/>
      <span className={cn("relative flex items-center justify-center rounded-full border border-white/20 bg-white/10 font-bold tracking-wide text-white/95 backdrop-blur-sm", isAvatar ? "h-[45%] w-[45%] text-xs sm:text-sm" : "h-12 w-12 text-base")}>
        {initials}
      </span>
      {showLabel && !isAvatar && alt && (<span className="absolute inset-x-2 bottom-2 line-clamp-2 text-center text-[11px] font-semibold leading-snug text-white/85">
          {alt}
        </span>)}
    </div>);
}
