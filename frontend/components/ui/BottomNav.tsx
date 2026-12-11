"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import Link from "next/link";
import { usePathname } from "next/navigation";
import {
    Award, BookOpen, Briefcase, Building2, Calendar, GraduationCap, Heart,
    LayoutDashboard, Map, Sparkles, Users, type LucideIcon,
} from "lucide-react";
import { cn } from "@/src/lib/utils";
import { useAuth } from "@/src/contexts/AuthContext";
import { UserRole } from "@/src/types/auth-types";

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

const ROLE_NAV_ITEMS: Record<string, BottomNavItem[]> = {
    [UserRole.SCHOOL_REP]: [
        { href: "/map", label: "Bản đồ", icon: Map },
        { href: "/school?tab=scholarships", label: "Học bổng", icon: Award },
        { href: "/school?tab=events", label: "Sự kiện", icon: Calendar },
        { href: "/teacher", label: "Học liệu", icon: BookOpen },
        { href: "/dashboard", label: "Bảng điều khiển", icon: LayoutDashboard },
    ],
    [UserRole.UNIVERSITY_REP]: [
        { href: "/map", label: "Bản đồ", icon: Map },
        { href: "/school?tab=scholarships", label: "Học bổng", icon: Award },
        { href: "/school?tab=events", label: "Sự kiện", icon: Calendar },
        { href: "/teacher", label: "Học liệu", icon: BookOpen },
        { href: "/dashboard", label: "Bảng điều khiển", icon: LayoutDashboard },
    ],
    [UserRole.TEACHER]: [
        { href: "/map", label: "Bản đồ", icon: Map },
        { href: "/teacher", label: "Học liệu", icon: BookOpen },
        { href: "/mentor", label: "Mentoring", icon: Calendar },
        { href: "/scholarships", label: "Học tập", icon: GraduationCap },
        { href: "/dashboard", label: "Bảng điều khiển", icon: LayoutDashboard },
    ],
    [UserRole.MENTOR]: [
        { href: "/map", label: "Bản đồ", icon: Map },
        { href: "/teacher", label: "Học liệu", icon: BookOpen },
        { href: "/mentor", label: "Mentoring", icon: Calendar },
        { href: "/scholarships", label: "Học tập", icon: GraduationCap },
        { href: "/dashboard", label: "Bảng điều khiển", icon: LayoutDashboard },
    ],
    [UserRole.SPONSOR]: [
        { href: "/map", label: "Bản đồ", icon: Map },
        { href: "/sponsor", label: "Tài trợ", icon: Heart },
        { href: "/impact-match", label: "Ghép nối", icon: Sparkles },
        { href: "/community", label: "Cộng đồng", icon: Users },
        { href: "/dashboard", label: "Bảng điều khiển", icon: LayoutDashboard },
    ],
    [UserRole.MODERATOR]: [
        { href: "/admin/content", label: "Duyệt", icon: Award },
        { href: "/community", label: "Cộng đồng", icon: Users },
        { href: "/admin/users", label: "Người dùng", icon: Building2 },
        { href: "/admin/dashboard", label: "Quản trị", icon: LayoutDashboard },
        { href: "/map", label: "Bản đồ", icon: Map },
    ],
    [UserRole.ADMIN]: [
        { href: "/admin/dashboard", label: "Quản trị", icon: LayoutDashboard },
        { href: "/admin/users", label: "Người dùng", icon: Users },
        { href: "/admin/content", label: "Duyệt", icon: Award },
        { href: "/community", label: "Cộng đồng", icon: Users },
        { href: "/map", label: "Bản đồ", icon: Map },
    ],
    [UserRole.SUPER_ADMIN]: [
        { href: "/admin/dashboard", label: "Quản trị", icon: LayoutDashboard },
        { href: "/admin/users", label: "Người dùng", icon: Users },
        { href: "/admin/content", label: "Duyệt", icon: Award },
        { href: "/community", label: "Cộng đồng", icon: Users },
        { href: "/map", label: "Bản đồ", icon: Map },
    ],
};

function isActive(pathname: string, href: string, idx: number, peers: BottomNavItem[]) {
    const [hrefPath, hrefQuery] = href.split("?");
    const path = (pathname || "").split("?")[0].replace(/\/$/, "");
    const samePath = path === hrefPath || path.startsWith(hrefPath + "/");
    if (!samePath) return false;
    if (!hrefQuery) return true;
    const currentQuery = (pathname || "").split("?")[1] ?? "";
    const tab = new URLSearchParams(currentQuery).get("tab");
    const myTab = new URLSearchParams(hrefQuery).get("tab");
    if (tab) return tab === myTab;

    return peers.findIndex((p) => p.href.split("?")[0] === hrefPath) === idx;
}

export function BottomNav({ className }: { className?: string }) {
    const pathname = usePathname() || "";
    const { user, loading: authLoading } = useAuth();
    const items = (!authLoading && user?.role && ROLE_NAV_ITEMS[user.role]) || NAV_ITEMS;
    return (<nav aria-label="Điều hướng chính" className={cn("fixed inset-x-0 bottom-0 z-nav md:hidden border-t border-border bg-card/95 backdrop-blur-md pb-[env(safe-area-inset-bottom)]", className)}>
      <div className="grid grid-cols-5">
        {items.map(({ href, label, icon: Icon }, idx) => {
            const active = isActive(pathname, href, idx, items);
            return (<Link key={`${href}-${idx}`} href={href} aria-label={label} aria-current={active ? "page" : undefined} className={cn("flex min-h-[52px] flex-col items-center justify-center gap-0.5 py-2 transition-colors duration-150 active:scale-[0.96]", active ? "text-primary" : "text-muted-foreground hover:text-foreground")}>
              <Icon className={cn("h-5 w-5", active && "stroke-[2.2]")} aria-hidden="true"/>
              <span className="max-w-full truncate px-0.5 text-[11px] font-medium leading-tight">{label}</span>
            </Link>);
        })}
      </div>
    </nav>);
}

export default BottomNav;
