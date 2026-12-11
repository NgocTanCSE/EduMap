"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { useCallback, useEffect, useMemo, useState, type ElementType } from "react";
import Link from "next/link";
import {
    AlertTriangle, Award, BookOpen, Calendar, Database, GraduationCap, Loader2,
    MapPin, RefreshCw, TrendingUp, Users, Wallet,
} from "lucide-react";
import { useAuth } from "@/src/contexts/AuthContext";
import { UserRole } from "@/src/types/auth-types";
import { authService } from "@/src/services/auth.service";

type Analytics = {
    content: Record<string, number>;
    provenance: { [k: string]: { sourced: number; total: number } };
    categories: Array<{ type_id: number; count: number }>;
    roles: Array<{ role: string; count: number }>;
    daily: Array<{ day: string | null; count: number }>;
};

const STAFF_ROLES: string[] = [UserRole.MODERATOR, UserRole.ADMIN, UserRole.SUPER_ADMIN];

const CATEGORY_LABELS: Record<number, string> = {
    1: "Đại học", 2: "Trường học", 3: "Thư viện", 4: "Nhà sách", 5: "Lab",
    6: "Wifi", 7: "Không gian xanh", 8: "Cafe", 9: "Nhà hàng", 10: "Chợ",
    11: "Cửa hàng", 0: "Khác",
};

const ROLE_LABELS: Record<string, string> = {
    admin: "Quản trị", moderator: "Kiểm duyệt", school: "Nhà trường",
    teacher: "Giáo viên", student: "Học sinh", sponsor: "Nhà tài trợ",
    school_rep: "Đại diện trường", university_rep: "Đại học", business_partner: "Doanh nghiệp",
    mentor: "Mentor", volunteer: "Tình nguyện", guest: "Khách",
    super_admin: "Quản trị cấp cao",
};

async function fetchAnalytics(): Promise<Analytics> {
    const token = authService.getAccessToken();
    const res = await fetch("/api/admin/analytics", {
        headers: { "Content-Type": "application/json", ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    });
    if (res.status === 202) {

        return { content: {}, provenance: {}, categories: [], roles: [], daily: [] } as Analytics;
    }
    const data = await res.json().catch(() => null);
    if (!res.ok) throw new Error((data as any)?.message || "Không tải được thống kê.");
    return (data?.data ?? data) as Analytics;
}

export default function AdminAnalyticsPage() {
    const { user, loading: authLoading } = useAuth();
    const [data, setData] = useState<Analytics | null>(null);
    const [loading, setLoading] = useState(true);
    const [error, setError] = useState<string | null>(null);

    const canView = !!user?.role && STAFF_ROLES.includes(user.role);

    const load = useCallback(async () => {
        setLoading(true);
        setError(null);
        try {
            setData(await fetchAnalytics());
        }
        catch (err) {
            setError(err instanceof Error ? err.message : "Không tải được thống kê.");
        }
        finally {
            setLoading(false);
        }
    }, []);

    useEffect(() => {
        if (authLoading) return;
        if (!canView) { setLoading(false); return; }
        void load();
    }, [authLoading, canView, load]);

    const provenance = useMemo<Record<string, { sourced: number; total: number }>>(
        () => (data?.provenance ?? {}) as Record<string, { sourced: number; total: number }>,
        [data],
    );

    const maxDaily = useMemo(
        () => Math.max(1, ...(data?.daily ?? []).map((d) => d.count)),
        [data],
    );

    const totalPoi = useMemo(
        () => (data?.categories ?? []).reduce((sum, c) => sum + c.count, 0),
        [data],
    );

    if (authLoading) {
        return <div className="flex min-h-[60vh] items-center justify-center"><Loader2 className="h-8 w-8 animate-spin text-primary" /></div>;
    }
    if (!canView) {
        return (
            <div className="mx-auto max-w-lg px-4 py-16 text-center">
                <h1 className="text-xl font-bold text-foreground">Không có quyền truy cập</h1>
                <p className="mt-2 text-sm text-muted-foreground">Trang này dành cho kiểm duyệt viên và quản trị viên.</p>
                <Link href="/dashboard" className="mt-5 inline-flex h-10 items-center rounded-xl bg-primary px-4 text-xs font-semibold text-primary-foreground">Về bảng điều khiển</Link>
            </div>
        );
    }

    return (
        <div className="w-full space-y-6">
            <section className="rounded-[22px] border border-border bg-card p-5 shadow-orvel sm:p-6">
                <div className="flex flex-wrap items-start justify-between gap-3">
                    <div className="flex items-center gap-3">
                        <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-secondary text-foreground/70">
                            <TrendingUp className="h-5 w-5" />
                        </div>
                        <div>
                            <h1 className="text-lg font-extrabold tracking-tight text-foreground sm:text-xl">Thống kê vận hành</h1>
                            <p className="text-xs text-muted-foreground">Số liệu đếm trực tiếp từ cơ sở dữ liệu — không có giá trị mô phỏng.</p>
                        </div>
                    </div>
                    <button type="button" onClick={() => void load()} disabled={loading}
                        className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-border bg-card px-3 text-xs font-semibold text-foreground hover:bg-secondary disabled:opacity-50">
                        <RefreshCw className={`h-3.5 w-3.5 ${loading ? "animate-spin" : ""}`} /> Làm mới
                    </button>
                </div>
            </section>

            {error && (
                <p className="flex items-center gap-2 rounded-xl border border-destructive/30 bg-destructive/10 px-3 py-2 text-xs text-destructive">
                    <AlertTriangle className="h-3.5 w-3.5 shrink-0" /> {error}
                </p>
            )}

            {loading && !data ? (
                <div className="flex justify-center py-16"><Loader2 className="h-7 w-7 animate-spin text-primary" /></div>
            ) : data ? (
                <>
                    <section className="grid grid-cols-2 gap-4 lg:grid-cols-4">
                        <StatCard icon={Users} label="Người dùng" value={data.content.users ?? 0} sub="chưa xoá mềm" />
                        <StatCard icon={MapPin} label="Điểm bản đồ" value={data.content.map_points ?? 0} sub="bảng map_points" />
                        <StatCard icon={Database} label="Địa điểm" value={data.content.locations ?? 0} sub="bảng locations" />
                        <StatCard icon={GraduationCap} label="Học bổng" value={data.content.scholarships ?? 0} sub="chưa xoá mềm" />
                        <StatCard icon={Calendar} label="Sự kiện" value={data.content.events ?? 0} sub="tổng" />
                        <StatCard icon={Wallet} label="Chiến dịch" value={data.content.campaigns ?? 0} sub={`${data.content.donations ?? 0} lượt ủng hộ`} />
                        <StatCard icon={BookOpen} label="Học liệu" value={data.content.materials ?? 0} sub="thư viện" />
                        <StatCard icon={Award} label="Việc làm & Thực tập" value={(data.content.jobs ?? 0) + (data.content.internships ?? 0)} sub={`${data.content.opportunities ?? 0} cơ hội`} />
                    </section>

                    <section className="grid gap-6 lg:grid-cols-2">
                        <div className="rounded-[22px] border border-border bg-card p-5 shadow-orvel sm:p-6">
                            <h2 className="text-base font-bold text-foreground">Điểm bản đồ theo loại</h2>
                            <p className="text-xs text-muted-foreground">Tổng {totalPoi.toLocaleString("vi-VN")} điểm từ map_points</p>
                            <ul className="mt-4 space-y-2">
                                {(data.categories ?? []).slice(0, 12).map((c) => {
                                    const pct = totalPoi > 0 ? Math.round((c.count / totalPoi) * 100) : 0;
                                    return (
                                        <li key={c.type_id} className="space-y-1">
                                            <div className="flex items-center justify-between text-xs">
                                                <span className="text-foreground">{CATEGORY_LABELS[c.type_id] ?? `Loại ${c.type_id}`}</span>
                                                <span className="font-mono text-muted-foreground">{c.count.toLocaleString("vi-VN")} · {pct}%</span>
                                            </div>
                                            <div className="h-1.5 w-full overflow-hidden rounded-full bg-border">
                                                <div className="h-full rounded-full bg-primary" style={{ width: `${pct}%` }} />
                                            </div>
                                        </li>
                                    );
                                })}
                            </ul>
                        </div>

                        <div className="rounded-[22px] border border-border bg-card p-5 shadow-orvel sm:p-6">
                            <h2 className="text-base font-bold text-foreground">Độ phủ nguồn dữ liệu</h2>
                            <p className="text-xs text-muted-foreground">Bản ghi có nguồn chính thức / tổng</p>
                            <ul className="mt-4 space-y-3">
                                {Object.keys(provenance).map((key) => {
                                    const v = provenance[key] ?? { sourced: 0, total: 0 };
                                    const pct = v.total > 0 ? Math.round((v.sourced / v.total) * 100) : 0;
                                    const good = pct >= 50;
                                    return (
                                        <li key={key} className="space-y-1">
                                            <div className="flex items-center justify-between text-xs">
                                                <span className="text-foreground capitalize">{key.replace(/_/g, " ")}</span>
                                                <span className={`font-mono font-bold ${good ? "text-success" : "text-warning"}`}>
                                                    {v.sourced.toLocaleString("vi-VN")}/{v.total.toLocaleString("vi-VN")} · {pct}%
                                                </span>
                                            </div>
                                            <div className="h-1.5 w-full overflow-hidden rounded-full bg-border">
                                                <div className={`h-full rounded-full ${good ? "bg-success" : "bg-warning"}`} style={{ width: `${pct}%` }} />
                                            </div>
                                        </li>
                                    );
                                })}
                            </ul>
                            {(provenance.education_stats?.sourced ?? 0) === 0 && (provenance.education_stats?.total ?? 0) > 0 && (
                                <p className="mt-4 flex items-start gap-2 rounded-xl border border-warning/30 bg-warning/10 p-3 text-[11px] leading-relaxed text-foreground">
                                    <AlertTriangle className="mt-0.5 h-3.5 w-3.5 shrink-0 text-warning" />
                                    Chỉ số giáo dục ({provenance.education_stats.total} dòng) chưa có nguồn chính thức nên KHÔNG hiển thị trên trang này. Chạy `cleanup_synthetic_education_stats.sql` để dọn.
                                </p>
                            )}
                        </div>
                    </section>

                    <section className="grid gap-6 lg:grid-cols-2">
                        <div className="rounded-[22px] border border-border bg-card p-5 shadow-orvel sm:p-6">
                            <h2 className="text-base font-bold text-foreground">Hoạt động 30 ngày</h2>
                            <p className="text-xs text-muted-foreground">Bài viết + quyên góp + học liệu theo ngày</p>
                            {(data.daily ?? []).length === 0 ? (
                                <p className="mt-6 rounded-xl border border-dashed border-border/80 bg-secondary/20 p-6 text-center text-xs text-muted-foreground">
                                    Chưa có hoạt động trong 30 ngày qua.
                                </p>
                            ) : (
                                <div className="mt-5 flex h-32 items-end gap-1">
                                    {(data.daily ?? []).map((d, index) => (
                                        <div key={`${d.day ?? "day"}-${index}`} className="group relative flex-1"
                                            title={`${d.day ?? ""}: ${d.count}`}>
                                            <div className="w-full rounded-t bg-primary/70 transition-colors group-hover:bg-primary"
                                                style={{ height: `${Math.max(4, (d.count / maxDaily) * 100)}%` }} />
                                        </div>
                                    ))}
                                </div>
                            )}
                        </div>

                        <div className="rounded-[22px] border border-border bg-card p-5 shadow-orvel sm:p-6">
                            <h2 className="text-base font-bold text-foreground">Người dùng theo vai trò</h2>
                            <p className="text-xs text-muted-foreground">Đếm thật từ bảng users</p>
                            <ul className="mt-4 space-y-2">
                                {(data.roles ?? []).map((r) => {
                                    const pct = (data.content.users ?? 0) > 0
                                        ? Math.round((r.count / data.content.users) * 100) : 0;
                                    return (
                                        <li key={r.role} className="flex items-center justify-between rounded-lg border border-border/70 bg-secondary/40 px-3 py-2 text-xs">
                                            <span className="text-foreground">{ROLE_LABELS[r.role] ?? r.role}</span>
                                            <span className="font-mono text-muted-foreground">{r.count} · {pct}%</span>
                                        </li>
                                    );
                                })}
                            </ul>
                        </div>
                    </section>
                </>
            ) : null}
        </div>
    );
}

function StatCard({ icon: Icon, label, value, sub }: {
    icon: ElementType;
    label: string;
    value: number;
    sub: string;
}) {
    return (
        <div className="rounded-[22px] border border-border bg-card p-4 shadow-orvel transition-shadow duration-300 hover:shadow-lg sm:p-5">
            <div className="flex h-8 w-8 items-center justify-center rounded-lg bg-secondary">
                <Icon className="h-4 w-4 text-foreground/70" />
            </div>
            <p className="mt-3 font-mono text-2xl font-black tracking-tight text-foreground sm:text-3xl">
                {value.toLocaleString("vi-VN")}
            </p>
            <p className="mt-1 text-[11px] font-bold uppercase tracking-wider text-muted-foreground">{label}</p>
            <p className="line-clamp-2 text-[10px] leading-snug text-muted-foreground/70">{sub}</p>
        </div>
    );
}
