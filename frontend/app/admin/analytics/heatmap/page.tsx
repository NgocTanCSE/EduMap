"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import React, { useCallback, useEffect, useMemo, useState } from "react";
import dynamic from "next/dynamic";
import Link from "next/link";
import { ArrowLeft, BarChart3, Loader2, MapPin, RefreshCw } from "lucide-react";
import { adminService } from "@/src/services/admin.service";

const MapWithNoSSR = dynamic(() => import("@/components/ui/MapComponent"), {
    ssr: false,
    loading: () => <div className="h-full w-full animate-pulse rounded-xl bg-muted" />,
});

type ContentCounts = Record<string, number>;
type Provenance = Record<string, { sourced: number; total: number }>;
interface AnalyticsPayload {
    content: ContentCounts;
    provenance: Provenance;
    categories: Array<{ type_id: number; count: number }>;
    roles: Array<{ role: string; count: number }>;
    daily: Array<{ day: string | null; count: number }>;
}

const CONTENT_ROWS: Array<{ key: string; label: string; hint: string }> = [
    { key: "users", label: "Người dùng", hint: "Tài khoản chưa xoá mềm" },
    { key: "map_points", label: "Điểm bản đồ", hint: "Ghim giáo dục đang có" },
    { key: "locations", label: "Địa điểm (OSM)", hint: "Nguồn OpenStreetMap" },
    { key: "scholarships", label: "Học bổng", hint: "Chưa xoá mềm" },
    { key: "events", label: "Sự kiện", hint: "Mọi trạng thái" },
    { key: "campaigns", label: "Chiến dịch quyên góp", hint: "Mọi trạng thái" },
    { key: "donations", label: "Lượt quyên góp", hint: "Đã ghi nhận" },
    { key: "posts", label: "Bài viết cộng đồng", hint: "Mọi trạng thái" },
    { key: "materials", label: "Học liệu", hint: "Thư viện số" },
    { key: "internships", label: "Thực tập", hint: "Tin đang có" },
    { key: "jobs", label: "Việc làm", hint: "Tin tuyển dụng" },
    { key: "opportunities", label: "Cơ hội", hint: "Cuộc thi, tài trợ" },
];

const PROVENANCE_ROWS: Array<{ key: string; label: string }> = [
    { key: "poi", label: "Điểm bản đồ" },
    { key: "locations", label: "Địa điểm OSM" },
    { key: "scholarships", label: "Học bổng" },
    { key: "education_stats", label: "Chỉ số giáo dục" },
];

function formatNumber(value: number | undefined): string {
    return typeof value === "number" && Number.isFinite(value) ? value.toLocaleString("vi-VN") : "—";
}

export default function AdminAnalyticsHeatmapPage() {
    const [data, setData] = useState<AnalyticsPayload | null>(null);
    const [loading, setLoading] = useState(true);
    const [error, setError] = useState<string | null>(null);
    const [updatedAt, setUpdatedAt] = useState<string>("—");
    const [metric, setMetric] = useState<"total" | "pending">("total");

    const load = useCallback(async () => {
        setLoading(true);
        setError(null);
        try {
            const payload = await adminService.getAnalytics();
            const body = (payload as any)?.data ?? payload;
            setData(body as AnalyticsPayload);
            setUpdatedAt(new Date().toLocaleTimeString("vi-VN"));
        } catch (err: any) {
            setError(err?.message || "Không tải được số liệu phân tích.");
        } finally {
            setLoading(false);
        }
    }, []);

    useEffect(() => {
        load();
    }, [load]);

    const mapTotal = useMemo(() => data?.content?.map_points ?? null, [data]);
    const emptyStats = useMemo(
        () => (data?.provenance?.education_stats?.total ?? 0) === 0,
        [data],
    );

    return (
        <div className="flex min-h-dvh flex-col bg-background text-foreground">
            <header className="flex flex-wrap items-center justify-between gap-3 border-b border-border bg-card px-4 py-4 sm:px-6">
                <div className="flex min-w-0 items-center gap-3">
                    <Link
                        href="/admin/analytics"
                        aria-label="Quay lại thống kê"
                        className="rounded-lg border border-border p-2 text-muted-foreground transition-colors hover:bg-muted hover:text-foreground"
                    >
                        <ArrowLeft className="h-4 w-4" />
                    </Link>
                    <div className="min-w-0">
                        <h1 className="truncate text-lg font-bold">Bản đồ mật độ</h1>
                        <p className="truncate text-xs text-muted-foreground">
                            Ghim thật trong tỉnh · cập nhật {updatedAt}
                        </p>
                    </div>
                </div>
                <div className="flex items-center gap-2">
                    <label htmlFor="metric" className="text-xs font-medium text-muted-foreground">
                        Hiển thị
                    </label>
                    <select
                        id="metric"
                        value={metric}
                        onChange={(e) => setMetric(e.target.value as "total" | "pending")}
                        className="form-select form-select-compact h-9"
                    >
                        <option value="total">Tổng điểm đang có</option>
                        <option value="pending">Chờ phê duyệt</option>
                    </select>
                    <button
                        type="button"
                        onClick={load}
                        disabled={loading}
                        className="inline-flex h-9 items-center gap-1.5 rounded-lg border border-border px-3 text-xs font-semibold transition-colors hover:bg-muted disabled:opacity-60"
                    >
                        <RefreshCw className={`h-3.5 w-3.5 ${loading ? "animate-spin" : ""}`} />
                        Tải lại
                    </button>
                </div>
            </header>

            <div className="flex min-h-0 flex-1 flex-col lg:flex-row">
                <aside className="w-full shrink-0 space-y-4 border-b border-border p-4 lg:w-80 lg:overflow-y-auto lg:border-b-0 lg:border-r">
                    <div className="card-surface p-4">
                        <h2 className="mb-3 flex items-center gap-1.5 text-xs font-bold uppercase tracking-wide text-muted-foreground">
                            <BarChart3 className="h-3.5 w-3.5" />
                            {metric === "total" ? "Quy mô dữ liệu" : "Chờ phê duyệt"}
                        </h2>
                        <div className="space-y-2">
                            {CONTENT_ROWS.map((row) => (
                                <div key={row.key} className="flex items-baseline justify-between gap-2">
                                    <span className="min-w-0 truncate text-xs text-foreground/80">{row.label}</span>
                                    <span className="shrink-0 font-mono text-xs font-semibold tabular-nums">
                                        {metric === "total" ? formatNumber(data?.content?.[row.key]) : "—"}
                                    </span>
                                </div>
                            ))}
                        </div>
                        <p className="mt-3 border-t border-border pt-2 text-[11px] leading-relaxed text-muted-foreground">
                            Đếm trực tiếp từ bảng dữ liệu. Không có số liệu mô phỏng.
                        </p>
                    </div>

                    <div className="card-surface p-4">
                        <h2 className="mb-3 text-xs font-bold uppercase tracking-wide text-muted-foreground">
                            Độ phủ nguồn
                        </h2>
                        <div className="space-y-3">
                            {PROVENANCE_ROWS.map((row) => {
                                const item = data?.provenance?.[row.key];
                                const total = item?.total ?? 0;
                                const sourced = item?.sourced ?? 0;
                                const pct = total > 0 ? Math.round((sourced / total) * 100) : 0;
                                return (
                                    <div key={row.key}>
                                        <div className="flex items-baseline justify-between gap-2 text-xs">
                                            <span className="min-w-0 truncate text-foreground/80">{row.label}</span>
                                            <span className="shrink-0 tabular-nums text-muted-foreground">
                                                {formatNumber(sourced)}/{formatNumber(total)}
                                            </span>
                                        </div>
                                        <div className="mt-1 h-1.5 w-full overflow-hidden rounded-full bg-muted">
                                            <div
                                                className={pct >= 50 ? "h-full bg-primary" : "h-full bg-warning"}
                                                style={{ width: `${pct}%` }}
                                            />
                                        </div>
                                    </div>
                                );
                            })}
                        </div>
                        {emptyStats && (
                            <p className="mt-3 rounded-lg border border-warning/30 bg-warning/10 px-2.5 py-2 text-[11px] leading-relaxed text-foreground/80">
                                Chỉ số giáo dục chưa có nguồn chính thức nên không hiển thị.
                            </p>
                        )}
                    </div>
                </aside>

                <section className="relative min-h-[320px] flex-1">
                    <div className="absolute inset-0">
                        <MapWithNoSSR />
                    </div>
                    {error && (
                        <div role="alert" className="absolute left-4 top-4 z-10 max-w-xs rounded-xl border border-destructive/30 bg-destructive/10 px-3 py-2 text-xs text-destructive backdrop-blur">
                            {error}
                        </div>
                    )}
                    {loading && !data && (
                        <div className="absolute inset-0 z-10 flex items-center justify-center bg-background/60">
                            <Loader2 className="h-6 w-6 animate-spin text-muted-foreground" />
                        </div>
                    )}
                    <div className="absolute bottom-4 left-4 z-10 rounded-xl border border-border bg-card/95 px-3 py-2 backdrop-blur">
                        <p className="flex items-center gap-1.5 text-[11px] font-semibold text-foreground/80">
                            <MapPin className="h-3 w-3 text-primary" />
                            {mapTotal === null ? "Đang tải…" : `${formatNumber(mapTotal)} điểm trên bản đồ`}
                        </p>
                        <Link href="/admin/analytics" className="mt-1 inline-block text-[11px] font-semibold text-primary hover:underline">
                            Xem bảng thống kê đầy đủ
                        </Link>
                    </div>
                </section>
            </div>
        </div>
    );
}
