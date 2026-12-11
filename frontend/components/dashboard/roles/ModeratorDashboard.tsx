"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { useEffect, useState } from "react";
import {
    RoleDashboardShell,
    type RoleDashboardShellProps,
} from "./RoleDashboardShell";
import {
    getRoleDashboard,
    type RoleDashboardPanelItem,
    type RoleDashboardUser,
} from "@/src/lib/role-dashboard";
import { communityService } from "@/src/services/community.service";
import { adminService } from "@/src/services/admin.service";
import { authService } from "@/src/services/auth.service";

export type ModeratorDashboardProps = {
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

const formatDateTime = (value?: string | null): string | undefined => {
    if (!value) return undefined;
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return value;
    return new Intl.DateTimeFormat("vi-VN", {
        day: "2-digit",
        month: "2-digit",
        year: "numeric",
        hour: "2-digit",
        minute: "2-digit",
    }).format(date);
};

type PendingRow = {
    id: string;
    title: string;
    sub?: string;
};

async function fetchPendingContent(): Promise<{ total: number; items: PendingRow[] }> {
    const types = ["event", "campaign", "scholarship"] as const;
    const token = authService.getAccessToken();
    const headers: Record<string, string> = { "Content-Type": "application/json" };
    if (token) headers.Authorization = `Bearer ${token}`;

    const results = await Promise.allSettled(
        types.map(async (type) => {
            const res = await fetch(`/api/admin/content/pending?type=${type}`, { headers });
            if (!res.ok) throw new Error(`Không thể tải nội dung chờ duyệt (${type})`);
            const json = await res.json();
            const data = json?.data ?? json;
            const items = Array.isArray(data?.items) ? data.items : [];
            const count =
                typeof data?.count === "number" && Number.isFinite(data.count)
                    ? data.count
                    : items.length;
            return { type, count, items } as { type: string; count: number; items: any[] };
        }),
    );

    let total = 0;
    const rows: PendingRow[] = [];
    const typeLabels: Record<string, string> = {
        event: "Sự kiện",
        campaign: "Chiến dịch",
        scholarship: "Học bổng",
    };

    results.forEach((result, index) => {
        if (result.status !== "fulfilled") return;
        total += result.value.count;
        result.value.items.slice(0, 3).forEach((raw, itemIndex) => {
            const row = (raw ?? {}) as Record<string, unknown>;
            rows.push({
                id: `${result.value.type}-${String(row.id ?? itemIndex)}`,
                title: String(row.title ?? "Nội dung"),
                sub: typeLabels[types[index]] ?? undefined,
            });
        });
    });

    return { total, items: rows.slice(0, 5) };
}

export function ModeratorDashboard({ user, variant = "page" }: ModeratorDashboardProps) {
    const config = getRoleDashboard("moderator");
    const [stats, setStats] = useState<Record<string, number>>({});
    const [panels, setPanels] = useState<Record<string, RoleDashboardPanelItem[]>>({});
    const [loading, setLoading] = useState(true);
    const [error, setError] = useState<string | undefined>(undefined);

    useEffect(() => {
        let cancelled = false;

        (async () => {
            const [postsRes, pendingRes, logsRes] = await Promise.allSettled([
                communityService.getPosts(1, 10),
                fetchPendingContent(),
                adminService.getAuditLogs({ page: 1, limit: 5 }),
            ]);

            if (cancelled) return;

            let failures = 0;
            const nextStats: Record<string, number> = {};
            const nextPanels: Record<string, RoleDashboardPanelItem[]> = {};

            if (postsRes.status === "fulfilled") {
                const posts = asArray(postsRes.value);
                nextStats.posts = posts.length;
                nextStats.comments = posts.reduce<number>((sum, raw) => {
                    const item = (raw ?? {}) as Record<string, unknown>;
                    const count = item.comment_count;
                    return sum + (typeof count === "number" && Number.isFinite(count) ? count : 0);
                }, 0);
                nextPanels.community = posts.slice(0, 5).map((raw, index) => {
                    const item = (raw ?? {}) as Record<string, unknown>;
                    const created = formatDateTime(
                        typeof item.created_at === "string" ? item.created_at : null,
                    );
                    const likes =
                        typeof item.like_count === "number" ? item.like_count : undefined;
                    return {
                        id: String(item.id ?? `post-${index}`),
                        title: String(item.title || item.content || "Bài viết"),
                        sub:
                            [created, likes !== undefined ? `${likes} lượt thích` : undefined]
                                .filter(Boolean)
                                .join(" · ") || undefined,
                    };
                });
            } else {
                failures += 1;
                nextStats.posts = 0;
                nextStats.comments = 0;
                nextPanels.community = [];
            }

            if (pendingRes.status === "fulfilled") {
                nextStats.pending = pendingRes.value.total;
                nextPanels.pending = pendingRes.value.items;
            } else {
                failures += 1;
                nextStats.pending = 0;
                nextPanels.pending = [];
            }

            if (logsRes.status === "fulfilled") {
                const logs = asArray(logsRes.value);
                const meta = (logsRes.value as Record<string, unknown> | null)?.meta;
                const total =
                    meta && typeof meta === "object" &&
                    typeof (meta as Record<string, unknown>).total === "number"
                        ? ((meta as Record<string, unknown>).total as number)
                        : logs.length;
                nextStats.reports = total;
            } else {
                failures += 1;
                nextStats.reports = 0;
            }

            setStats(nextStats);
            setPanels(nextPanels);
            setLoading(false);
            setError(
                failures === 3
                    ? "Chưa tải được số liệu từ máy chủ. Vui lòng thử lại sau."
                    : undefined,
            );
        })();

        return () => {
            cancelled = true;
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
