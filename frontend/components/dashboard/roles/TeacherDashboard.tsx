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
import { libraryService } from "@/src/services/library.service";
import { mentorService } from "@/src/services/mentor.service";
import { certificateService } from "@/src/services/certificate.service";

export type TeacherDashboardProps = {
    user: RoleDashboardUser | null;
    variant?: "page" | "drawer";
};

const asArray = (value: unknown): unknown[] => {
    if (Array.isArray(value)) return value;
    if (value && typeof value === "object") {
        const obj = value as Record<string, unknown>;
        if (Array.isArray(obj.items)) return obj.items;
        if (Array.isArray(obj.data)) return obj.data;
        if (Array.isArray(obj.bookings)) return obj.bookings;
        if (Array.isArray(obj.certificates)) return obj.certificates;
    }
    return [];
};

const totalOf = (value: unknown, fallback: number): number => {
    if (value && typeof value === "object") {
        const obj = value as Record<string, unknown>;
        const meta = obj.meta;
        if (meta && typeof meta === "object") {
            const total = (meta as Record<string, unknown>).totalItems;
            if (typeof total === "number" && Number.isFinite(total)) return total;
        }
        if (typeof obj.total === "number" && Number.isFinite(obj.total)) return obj.total;
    }
    return fallback;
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

function libraryItemsFrom(value: unknown): unknown[] {
    if (!value || typeof value !== "object") return [];
    const obj = value as Record<string, unknown>;
    if (Array.isArray(obj.resources)) return obj.resources;
    return asArray(value);
}

export function TeacherDashboard({ user, variant = "page" }: TeacherDashboardProps) {
    const config = getRoleDashboard("teacher");
    const [stats, setStats] = useState<Record<string, number>>({});
    const [panels, setPanels] = useState<Record<string, RoleDashboardPanelItem[]>>({});
    const [loading, setLoading] = useState(true);
    const [error, setError] = useState<string | undefined>(undefined);

    useEffect(() => {
        let cancelled = false;

        (async () => {
            const [materialsRes, bookingsRes, certificatesRes] = await Promise.allSettled([
                libraryService.searchMaterials("", undefined, undefined, 1, 100),
                mentorService.getMyBookings(),
                certificateService.getPortfolio(),
            ]);

            if (cancelled) return;

            let failures = 0;
            const nextStats: Record<string, number> = {};
            const nextPanels: Record<string, RoleDashboardPanelItem[]> = {};

            if (materialsRes.status === "fulfilled") {
                const items = libraryItemsFrom(materialsRes.value);
                nextStats.materials = totalOf(materialsRes.value, items.length);
                nextPanels.materials = items.slice(0, 5).map((raw, index) => {
                    const item = (raw ?? {}) as Record<string, unknown>;
                    const subject = typeof item.subject === "string" ? item.subject : undefined;
                    const type = typeof item.type === "string" ? item.type : undefined;
                    return {
                        id: String(item.id ?? `material-${index}`),
                        title: String(item.title ?? "Học liệu"),
                        sub: [type, subject].filter(Boolean).join(" · ") || undefined,
                    };
                });
            } else {
                failures += 1;
                nextStats.materials = 0;
                nextPanels.materials = [];
            }

            if (bookingsRes.status === "fulfilled") {
                const bookings = asArray(bookingsRes.value)
                    .map((raw) => (raw ?? {}) as Record<string, unknown>);
                nextStats.mentoring_sessions = totalOf(bookingsRes.value, bookings.length);
                nextStats.students = new Set(
                    bookings
                        .map((b) => (typeof b.student_id === "string" ? b.student_id : ""))
                        .filter(Boolean),
                ).size;
                const now = Date.now();
                nextPanels.mentoring = bookings
                    .filter((b) => {
                        const start = typeof b.slot_start === "string" ? Date.parse(b.slot_start) : NaN;
                        return Number.isFinite(start) && start >= now;
                    })
                    .sort((a, b) => {
                        const aStart = typeof a.slot_start === "string" ? Date.parse(a.slot_start) : 0;
                        const bStart = typeof b.slot_start === "string" ? Date.parse(b.slot_start) : 0;
                        return aStart - bStart;
                    })
                    .slice(0, 5)
                    .map((b, index) => ({
                        id: String(b.id ?? `booking-${index}`),
                        title:
                            (typeof b.student_name === "string" && b.student_name) ||
                            (typeof b.mentor_name === "string" && b.mentor_name) ||
                            "Buổi mentoring",
                        sub:
                            [formatDateTime(typeof b.slot_start === "string" ? b.slot_start : null),
                             typeof b.status === "string" ? b.status : undefined]
                                .filter(Boolean)
                                .join(" · ") || undefined,
                    }));
            } else {
                failures += 1;
                nextStats.mentoring_sessions = 0;
                nextStats.students = 0;
                nextPanels.mentoring = [];
            }

            if (certificatesRes.status === "fulfilled") {
                const certs = asArray(certificatesRes.value);
                nextStats.certificates = totalOf(certificatesRes.value, certs.length);
            } else {
                failures += 1;
                nextStats.certificates = 0;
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
