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
import { impactMatchService } from "@/src/services/impact-match.service";
import { donateService } from "@/src/services/donate.service";

export type SponsorDashboardProps = {
    user: RoleDashboardUser | null;
    variant?: "page" | "drawer";
};

const asArray = (value: unknown): unknown[] => {
    if (Array.isArray(value)) return value;
    if (value && typeof value === "object") {
        const obj = value as Record<string, unknown>;
        if (Array.isArray(obj.items)) return obj.items;
        if (Array.isArray(obj.data)) return obj.data;
        if (Array.isArray(obj.ranked_matches)) return obj.ranked_matches;
    }
    return [];
};

const totalOf = (value: unknown, fallback: number): number => {
    if (value && typeof value === "object") {
        const obj = value as Record<string, unknown>;
        const meta = obj.meta;
        if (meta && typeof meta === "object") {
            const total = (meta as Record<string, unknown>).totalItems ?? (meta as Record<string, unknown>).total;
            if (typeof total === "number" && Number.isFinite(total)) return total;
        }
        if (typeof obj.total === "number" && Number.isFinite(obj.total)) return obj.total;
    }
    return fallback;
};

const formatMoney = (value: unknown): string | undefined => {
    const num = typeof value === "number" ? value : Number(value);
    if (!Number.isFinite(num)) return undefined;
    return new Intl.NumberFormat("vi-VN", {
        style: "currency",
        currency: "VND",
        maximumFractionDigits: 0,
    }).format(num);
};

const progressOf = (value: unknown): number | undefined => {
    if (value && typeof value === "object") {
        const obj = value as Record<string, unknown>;
        const score = obj.impact_score;
        if (typeof score === "number" && Number.isFinite(score)) {
            return Math.round(Math.min(100, Math.max(0, score)));
        }
        const data = obj.data;
        if (data && typeof data === "object") {
            const nested = (data as Record<string, unknown>).impact_score;
            if (typeof nested === "number" && Number.isFinite(nested)) {
                return Math.round(Math.min(100, Math.max(0, nested)));
            }
        }
    }
    return undefined;
};

export function SponsorDashboard({ user, variant = "page" }: SponsorDashboardProps) {
    const config = getRoleDashboard("sponsor");
    const [stats, setStats] = useState<Record<string, number>>({});
    const [panels, setPanels] = useState<Record<string, RoleDashboardPanelItem[]>>({});
    const [loading, setLoading] = useState(true);
    const [error, setError] = useState<string | undefined>(undefined);

    useEffect(() => {
        let cancelled = false;

        (async () => {
            const [needsRes, campaignsRes, rankingsRes] = await Promise.allSettled([
                impactMatchService.getNeeds({ page: 1, limit: 50 }),
                donateService.getAllCampaigns(),
                impactMatchService.getCachedRankings(),
            ]);

            if (cancelled) return;

            let failures = 0;
            const nextStats: Record<string, number> = {};
            const nextPanels: Record<string, RoleDashboardPanelItem[]> = {};

            if (needsRes.status === "fulfilled") {
                const needs = asArray(needsRes.value);
                nextStats.needs = totalOf(needsRes.value, needs.length);
                nextPanels.needs = needs.slice(0, 5).map((raw, index) => {
                    const item = (raw ?? {}) as Record<string, unknown>;
                    const category = typeof item.category === "string" ? item.category : undefined;
                    const urgency = typeof item.urgency === "string" ? item.urgency : undefined;
                    const cost = formatMoney(item.cost_estimate);
                    return {
                        id: String(item.id ?? `need-${index}`),
                        title: String(item.title ?? "Nhu cầu tài trợ"),
                        sub:
                            [category, urgency, cost].filter(Boolean).join(" · ") || undefined,
                    };
                });
            } else {
                failures += 1;
                nextStats.needs = 0;
                nextPanels.needs = [];
            }

            if (rankingsRes.status === "fulfilled") {
                const matches = asArray(rankingsRes.value);
                nextStats.matches = totalOf(rankingsRes.value, matches.length);
            } else {
                failures += 1;
                nextStats.matches = 0;
            }

            if (campaignsRes.status === "fulfilled") {
                const campaigns = asArray(campaignsRes.value);
                nextStats.campaigns = campaigns.length;
                nextPanels.campaigns = campaigns.slice(0, 5).map((raw, index) => {
                    const item = (raw ?? {}) as Record<string, unknown>;
                    const current = formatMoney(item.current_amount);

                    const targetRaw = Number(item.target_amount);
                    const target = Number.isFinite(targetRaw) && targetRaw > 0
                        ? formatMoney(targetRaw)
                        : undefined;
                    return {
                        id: String(item.id ?? `campaign-${index}`),
                        title: String(item.title ?? "Chiến dịch"),
                        sub:
                            current && target
                                ? `${current} / ${target}`
                                : current
                                    ? `Chưa đặt mục tiêu · Đã nhận ${current}`
                                    : typeof item.address === "string"
                                        ? item.address
                                        : undefined,
                    };
                });
            } else {
                failures += 1;
                nextStats.campaigns = 0;
                nextPanels.campaigns = [];
            }

            nextStats.impact = progressOf(
                rankingsRes.status === "fulfilled" ? rankingsRes.value : null,
            ) ?? 0;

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
