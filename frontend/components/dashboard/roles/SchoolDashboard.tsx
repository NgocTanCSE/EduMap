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
import { scholarshipService } from "@/src/services/scholarship.service";
import { eventsService } from "@/src/services/events.service";
import { intlService } from "@/src/services/intl.service";
import { authService } from "@/src/services/auth.service";

export type SchoolDashboardProps = {
    user: RoleDashboardUser | null;
    variant?: "page" | "drawer";
};

const asArray = (value: unknown): unknown[] => {
    if (Array.isArray(value)) return value;
    if (value && typeof value === "object") {
        const obj = value as Record<string, unknown>;
        if (Array.isArray(obj.items)) return obj.items;
        if (Array.isArray(obj.data)) return obj.data;
    }
    return [];
};

const totalOf = (value: unknown, fallback: number): number => {
    if (value && typeof value === "object") {
        const meta = (value as Record<string, unknown>).meta;
        if (meta && typeof meta === "object") {
            const total = (meta as Record<string, unknown>).totalItems;
            if (typeof total === "number" && Number.isFinite(total)) return total;
        }
        const total = (value as Record<string, unknown>).total;
        if (typeof total === "number" && Number.isFinite(total)) return total;
    }
    return fallback;
};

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

async function fetchMapTotal(): Promise<number> {
    const token = authService.getAccessToken();
    try {
        const res = await fetch("/api/map/stats", {
            headers: {
                "Content-Type": "application/json",
                ...(token ? { Authorization: `Bearer ${token}` } : {}),
            },
        });
        if (!res.ok) return 0;
        const json = await res.json();
        const data = json?.data ?? json;
        const total = data?.total;
        return typeof total === "number" && Number.isFinite(total) ? total : 0;
    } catch {
        return 0;
    }
}

export function SchoolDashboard({ user, variant = "page" }: SchoolDashboardProps) {
    const config = getRoleDashboard("school");
    const [stats, setStats] = useState<Record<string, number>>({});
    const [panels, setPanels] = useState<Record<string, RoleDashboardPanelItem[]>>({});
    const [loading, setLoading] = useState(true);
    const [error, setError] = useState<string | undefined>(undefined);

    useEffect(() => {
        let cancelled = false;

        (async () => {
            const [scholarshipsRes, eventsRes, mapRes, programsRes] = await Promise.allSettled([
                scholarshipService.getScholarships(1, 100),
                eventsService.getAllEvents(),
                fetchMapTotal(),
                intlService.getPrograms(),
            ]);

            if (cancelled) return;

            let failures = 0;
            const nextStats: Record<string, number> = {};
            const nextPanels: Record<string, RoleDashboardPanelItem[]> = {};

            if (scholarshipsRes.status === "fulfilled") {
                const items = asArray(scholarshipsRes.value);
                nextStats.scholarships = totalOf(scholarshipsRes.value, items.length);
                nextPanels.scholarships = items.slice(0, 5).map((raw, index) => {
                    const item = (raw ?? {}) as Record<string, unknown>;
                    const provider = typeof item.provider === "string" ? item.provider : undefined;
                    const deadline = formatDate(
                        typeof item.deadline === "string" ? item.deadline : null,
                    );
                    const sub = [provider, deadline ? `Hạn ${deadline}` : null]
                        .filter(Boolean)
                        .join(" · ");
                    return {
                        id: String(item.id ?? `scholarship-${index}`),
                        title: String(item.title ?? "Học bổng"),
                        sub: sub || undefined,
                    };
                });
            } else {
                failures += 1;
                nextStats.scholarships = 0;
                nextPanels.scholarships = [];
            }

            if (eventsRes.status === "fulfilled") {
                const events = asArray(eventsRes.value);
                nextStats.events = events.length;
                const now = Date.now();
                nextPanels.events = events
                    .map((raw) => (raw ?? {}) as Record<string, unknown>)
                    .filter((item) => {
                        const start = typeof item.start_date === "string" ? Date.parse(item.start_date) : NaN;
                        return Number.isFinite(start) && start >= now;
                    })
                    .sort((a, b) => {
                        const aStart = typeof a.start_date === "string" ? Date.parse(a.start_date) : 0;
                        const bStart = typeof b.start_date === "string" ? Date.parse(b.start_date) : 0;
                        return aStart - bStart;
                    })
                    .slice(0, 5)
                    .map((item, index) => ({
                        id: String(item.id ?? `event-${index}`),
                        title: String(item.title ?? "Sự kiện"),
                        sub:
                            [formatDate(typeof item.start_date === "string" ? item.start_date : null),
                             typeof item.address === "string" ? item.address : undefined]
                                .filter(Boolean)
                                .join(" · ") || undefined,
                    }));
            } else {
                failures += 1;
                nextStats.events = 0;
                nextPanels.events = [];
            }

            if (mapRes.status === "fulfilled") {
                nextStats.map_points = mapRes.value;
            } else {
                failures += 1;
                nextStats.map_points = 0;
            }

            if (programsRes.status === "fulfilled") {
                nextStats.admissions = asArray(programsRes.value).length;
            } else {
                failures += 1;
                nextStats.admissions = 0;
            }

            setStats(nextStats);
            setPanels(nextPanels);
            setLoading(false);
            setError(
                failures === 4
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
