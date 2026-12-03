"use client";

import { useEffect, useRef, useState } from "react";
import {
    RoleDashboardShell,
    type RoleDashboardShellProps,
} from "./RoleDashboardShell";
import {
    getRoleDashboard,
    type RoleDashboardPanelItem,
    type RoleDashboardUser,
} from "@/src/lib/role-dashboard";
import { adminService } from "@/src/services/admin.service";
import { communityService } from "@/src/services/community.service";

export type AdminDashboardProps = {
    user: RoleDashboardUser | null;
    variant?: "page" | "drawer";
};

const asArray = (value: unknown): unknown[] => {
    if (Array.isArray(value)) return value;
    if (value && typeof value === "object") {
        const obj = value as Record<string, unknown>;
        if (Array.isArray(obj.items)) return obj.items;
        if (Array.isArray(obj.data)) return obj.data;
        if (Array.isArray(obj.posts)) return obj.posts;
    }
    return [];
};

const numeric = (value: unknown): number | undefined =>
    typeof value === "number" && Number.isFinite(value) ? value : undefined;

const formatDate = (value?: string | null): string | undefined => {
    if (!value) return undefined;
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return value;
    return new Intl.DateTimeFormat("vi-VN", {
        day: "2-digit",
        month: "2-digit",
        year: "numeric",
    }).format(date);
};

const roleLabel: Record<string, string> = {
    admin: "Quản trị",
    moderator: "Kiểm duyệt",
    school: "Nhà trường",
    teacher: "Giảng viên",
    student: "Học sinh",
    sponsor: "Nhà tài trợ",
};

export function AdminDashboard({ user, variant = "page" }: AdminDashboardProps) {
    const config = getRoleDashboard("admin");
    const [stats, setStats] = useState<Record<string, number>>({});
    const [panels, setPanels] = useState<Record<string, RoleDashboardPanelItem[]>>({});
    const [loading, setLoading] = useState(true);
    const [error, setError] = useState<string | undefined>(undefined);
    const cancelledRef = useRef(false);

    useEffect(() => {
        cancelledRef.current = false;

        (async () => {
            const [statsRes, usersRes, postsRes] = await Promise.allSettled([
                adminService.getStats(),
                adminService.getUsers({ page: 1, limit: 5 }),
                communityService.getPosts(1, 10),
            ]);

            if (cancelledRef.current) return;

            let failures = 0;
            const nextStats: Record<string, number> = {};
            const nextPanels: Record<string, RoleDashboardPanelItem[]> = {};

            if (statsRes.status === "fulfilled") {
                const data = (statsRes.value ?? {}) as Record<string, unknown>;
                nextStats.users = numeric(data.total_users) ?? 0;
                nextStats.events = numeric(data.upcoming_events) ?? 0;
                nextStats.scholarships = numeric(data.total_scholarships) ?? 0;
            } else {
                failures += 1;
                nextStats.users = 0;
                nextStats.events = 0;
                nextStats.scholarships = 0;
            }

            if (usersRes.status === "fulfilled") {
                const usersPayload = usersRes.value as unknown as Record<string, unknown>;
                const items = asArray(usersPayload).map(
                    (raw) => (raw ?? {}) as Record<string, unknown>,
                );
                const meta = usersPayload?.meta;
                const total =
                    meta && typeof meta === "object"
                        ? numeric((meta as Record<string, unknown>).total)
                        : undefined;
                if (nextStats.users === 0 && total !== undefined) {
                    nextStats.users = total;
                }
                nextPanels.users = items.slice(0, 5).map((item, index) => {
                    const role =
                        typeof item.role === "string"
                            ? roleLabel[item.role] ?? item.role
                            : undefined;
                    const created = formatDate(
                        typeof item.created_at === "string" ? item.created_at : null,
                    );
                    return {
                        id: String(item.id ?? `user-${index}`),
                        title:
                            (typeof item.full_name === "string" && item.full_name) ||
                            (typeof item.email === "string" && item.email) ||
                            "Người dùng",
                        sub: [role, created].filter(Boolean).join(" · ") || undefined,
                    };
                });
            } else {
                failures += 1;
                nextPanels.users = [];
            }

            if (postsRes.status === "fulfilled") {
                const posts = asArray(postsRes.value);
                const total = numeric((postsRes.value as Record<string, unknown> | null)?.total);
                nextStats.posts = total ?? posts.length;
            } else {
                failures += 1;
                nextStats.posts = 0;
            }

            setStats(nextStats);
            setPanels(nextPanels);
            setLoading(false);
            setError(
                failures === 3
                    ? "Chưa tải được số liệu hệ thống. Các chỉ số đang hiển thị 0."
                    : undefined,
            );

            // The data-quality report is an AI job (up to 45s). It runs after the
            // shell renders so a slow ai-service never blocks the whole dashboard.
            try {
                const report = await adminService.getDataQualityReport({ limit: 200 });
                if (cancelledRef.current) return;
                const anomalies = Array.isArray(report?.anomalies) ? report.anomalies : [];
                setPanels((prev) => ({
                    ...prev,
                    quality: anomalies.slice(0, 5).map((item, index) => ({
                        id: String(item.id ?? `anomaly-${index}`),
                        title: item.name || item.category || "Điểm dữ liệu",
                        sub:
                            (Array.isArray(item.reasons) && item.reasons[0]) ||
                            (typeof item.priority === "string"
                                ? `Ưu tiên ${item.priority}`
                                : undefined),
                    })),
                }));
            } catch {
                // degraded: the panel keeps its honest empty state
            }
        })();

        return () => {
            cancelledRef.current = true;
        };
    }, []);

    const shellProps: RoleDashboardShellProps = {
        config,
        user,
        variant,
        stats,
        panels,
        loading,
        error,
    };

    return <RoleDashboardShell {...shellProps} />;
}
