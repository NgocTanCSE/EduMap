import { useEffect } from "react";

/**
 * Đóng modal khi bấm Esc và khoá cuộn nền.
 *
 * Các modal tự viết trong repo (`fixed inset-0 z-modal …`) không dùng
 * `DetailPopup` nên trước đây chỉ đóng được bằng nút X — người dùng bàn phím bị
 * kẹt trong hộp thoại (§A11Y). `active` = `false` thì hook không gắn gì.
 */
export function useEscapeKey(active: boolean, onEscape: () => void) {
    useEffect(() => {
        if (!active || typeof document === "undefined")
            return;
        const onKeyDown = (event: KeyboardEvent) => {
            if (event.key === "Escape")
                onEscape();
        };
        document.addEventListener("keydown", onKeyDown);
        const previous = document.body.style.overflow;
        document.body.style.overflow = "hidden";
        return () => {
            document.removeEventListener("keydown", onKeyDown);
            document.body.style.overflow = previous;
        };
    }, [active, onEscape]);
}

export default useEscapeKey;
