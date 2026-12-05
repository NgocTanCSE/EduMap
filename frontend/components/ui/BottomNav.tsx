"use client";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { Briefcase, GraduationCap, Map, Sparkles, Users, type LucideIcon } from "lucide-react";
import { cn } from "@/src/lib/utils";

type BottomNavItem = {
    href: string;
    label: string;
    icon: LucideIcon;
};

const NAV_ITEMS: BottomNavItem[] = [
    { href: "/map", label: "Bản đồ", icon: Map },
    { href: "/scholarships", label: "Học tập", icon: GraduationCap },
    { href: "/career", label: "Hướng nghiệp", icon: Briefcase },
    { href: "/community", label: "Cộng đồng", icon: Users },
    { href: "/ai-chat", label: "Trợ lý AI", icon: Sparkles },
];

function isActive(pathname: string, href: string) {
    const path = (pathname || "").split("?")[0].replace(/\/$/, "");
    return path === href || path.startsWith(href + "/");
}

export function BottomNav({ className }: { className?: string }) {
    const pathname = usePathname() || "";
    return (<nav aria-label="Điều hướng chính" className={cn("fixed inset-x-0 bottom-0 z-[55] md:hidden border-t border-border bg-card/95 backdrop-blur-md pb-[env(safe-area-inset-bottom)]", className)}>
      <div className="grid grid-cols-5">
        {NAV_ITEMS.map(({ href, label, icon: Icon }) => {
            const active = isActive(pathname, href);
            return (<Link key={href} href={href} aria-label={label} aria-current={active ? "page" : undefined} className={cn("flex min-h-[52px] flex-col items-center justify-center gap-0.5 py-2 transition-colors duration-150 active:scale-[0.96]", active ? "text-primary" : "text-muted-foreground hover:text-foreground")}>
              <Icon className={cn("h-5 w-5", active && "stroke-[2.2]")} aria-hidden="true"/>
              <span className="max-w-full truncate px-0.5 text-[10px] font-medium leading-none">{label}</span>
            </Link>);
        })}
      </div>
    </nav>);
}

export default BottomNav;
