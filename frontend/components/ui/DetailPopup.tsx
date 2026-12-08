"use client";
import React, { useEffect, useRef } from "react";
import { X } from "lucide-react";
import { cn } from "@/src/lib/utils";
interface DetailPopupProps {
    open: boolean;
    onClose: () => void;
    title?: string;
    subtitle?: React.ReactNode;
    children: React.ReactNode;
    contentClassName?: string;
    maxWidth?: "sm" | "md" | "lg" | "xl" | "2xl" | "3xl" | "4xl" | "5xl" | "6xl" | "7xl";
}
const MAX_WIDTH_CLASS = {
    sm: "max-w-sm",
    md: "max-w-md",
    lg: "max-w-lg",
    xl: "max-w-xl",
    "2xl": "max-w-2xl",
    "3xl": "max-w-3xl",
    "4xl": "max-w-4xl",
    "5xl": "max-w-5xl",
    "6xl": "max-w-6xl",
    "7xl": "max-w-7xl",
} as const;
export function DetailPopup({ open, onClose, title, subtitle, children, contentClassName, maxWidth = "2xl", }: DetailPopupProps) {
    const panelRef = useRef<HTMLDivElement>(null);
    const closeRef = useRef<HTMLButtonElement>(null);
    useEffect(() => {
        if (!open)
            return;
        const onKey = (e: KeyboardEvent) => {
            if (e.key === "Escape") {
                onClose();
                return;
            }
            // Giữ focus trong panel: Tab từ phần tử cuối quay về đầu thay vì
            // nhảy ra nội dung phía sau lớp phủ (§A11Y).
            if (e.key !== "Tab" || !panelRef.current)
                return;
            const focusable = panelRef.current.querySelectorAll<HTMLElement>('a[href], button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])');
            if (focusable.length === 0)
                return;
            const first = focusable[0];
            const last = focusable[focusable.length - 1];
            if (e.shiftKey && document.activeElement === first) {
                e.preventDefault();
                last.focus();
            }
            else if (!e.shiftKey && document.activeElement === last) {
                e.preventDefault();
                first.focus();
            }
        };
        document.addEventListener("keydown", onKey);
        const prevOverflow = document.body.style.overflow;
        document.body.style.overflow = "hidden";
        const previouslyFocused = document.activeElement as HTMLElement | null;
        // Đưa focus vào panel để trình đọc màn hình đọc tiêu đề thay vì nội dung nền.
        closeRef.current?.focus();
        return () => {
            document.removeEventListener("keydown", onKey);
            document.body.style.overflow = prevOverflow;
            previouslyFocused?.focus?.();
        };
    }, [open, onClose]);
    if (!open)
        return null;
    return (<div className="fixed inset-0 z-overlay flex items-center justify-center bg-black/60 backdrop-blur-sm" onClick={onClose} role="presentation">
      <div ref={panelRef} role="dialog" aria-modal="true" aria-label={typeof title === "string" ? title : "Chi tiết"} className={cn("fixed inset-y-0 right-0 z-drawer w-full bg-card border-l border-border shadow-2xl transform transition-transform duration-300 ease-out flex flex-col", MAX_WIDTH_CLASS[maxWidth], maxWidth === "2xl" ? "max-w-[40rem]" : "")} onClick={(e) => e.stopPropagation()} style={{
            width: "min(100% - 2rem, var(--popup-w, 640px))",
            maxWidth: "var(--popup-w, 640px)",
        }}>
        <div className="flex items-center justify-between p-4 border-b border-border shrink-0">
          <div className="min-w-0 flex-1">
            {title && (<h3 className="text-lg font-bold text-foreground truncate">
                {title}
              </h3>)}
            {subtitle && (<div className="text-xs text-muted-foreground/70 mt-0.5 truncate">
                {subtitle}
              </div>)}
          </div>
          <button ref={closeRef} onClick={onClose} className="ml-3 shrink-0 rounded-lg p-1.5 text-muted-foreground transition-colors hover:bg-muted hover:text-foreground focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-ring" aria-label="Đóng">
            <X className="w-5 h-5"/>
          </button>
        </div>

        <div className={cn("flex-1 overflow-y-auto scrollbar-thin p-6 space-y-4", contentClassName)}>
          {children}
        </div>
      </div>
    </div>);
}
