"use client";
import { useCallback, useEffect, useMemo, useState } from "react";
import Link from "next/link";
import { AlertTriangle, Award, Calendar, Check, Loader2, ShieldCheck } from "lucide-react";
import { useAuth } from "@/src/contexts/AuthContext";
import { UserRole } from "@/src/types/auth-types";
import { authService } from "@/src/services/auth.service";
import { toast } from "@/src/lib/toast";

type PendingRow = {
    id: string;
    title?: string | null;
    address?: string | null;
    start_date?: string | null;
    provider?: string | null;
    deadline?: string | null;
};

const KIND_META = [
    { type: "event", label: "Sự kiện", icon: Calendar },
    { type: "campaign", label: "Chiến dịch", icon: Award },
    { type: "scholarship", label: "Học bổng", icon: Award },
] as const;

const STAFF_ROLES: string[] = [UserRole.MODERATOR, UserRole.ADMIN, UserRole.SUPER_ADMIN];

async function apiFetch(path: string, init: RequestInit = {}) {
    const token = authService.getAccessToken();
    const res = await fetch(path, {
        ...init,
        headers: {
            "Content-Type": "application/json",
            ...(token ? { Authorization: `Bearer ${token}` } : {}),
            ...(init.headers || {}),
        },
    });
    const json = await res.json().catch(() => null);
    if (!res.ok) throw new Error(json?.message || `Yêu cầu thất bại (${res.status})`);
    return json?.data ?? json;
}

function unwrapList(payload: any): any[] {
    if (Array.isArray(payload)) return payload;
    if (Array.isArray(payload?.items)) return payload.items;
    return [];
}

function formatDate(value?: string | null): string {
    if (!value) return "Chưa xác định";
    const d = new Date(value);
    return Number.isNaN(d.getTime()) ? "Chưa xác định" : d.toLocaleDateString("vi-VN");
}

export default function AdminContentPage() {
    const { user, isLoggedIn, loading: authLoading } = useAuth();
    const [tab, setTab] = useState<"event" | "campaign" | "scholarship">("event");
    const [rows, setRows] = useState<Record<string, PendingRow[]>>({});
    const [loading, setLoading] = useState(true);
    const [error, setError] = useState<string | null>(null);

    const canUse = isLoggedIn && user?.role && STAFF_ROLES.includes(user.role);

    const load = useCallback(async () => {
        setLoading(true);
        setError(null);
        const results = await Promise.allSettled(
            KIND_META.map((k) => apiFetch(`/api/admin/content/pending?type=${k.type}`))
        );
        const next: Record<string, PendingRow[]> = {};
        let failed = 0;
        results.forEach((r, i) => {
            const type = KIND_META[i].type;
            if (r.status === "fulfilled") next[type] = unwrapList(r.value);
            else { next[type] = []; failed += 1; }
        });
        setRows(next);
        if (failed === KIND_META.length) setError("Không tải được hàng chờ duyệt.");
        setLoading(false);
    }, []);

    useEffect(() => {
        if (authLoading) return;
        if (!canUse) { setLoading(false); return; }
        void load();
    }, [authLoading, canUse, load]);

    const current = useMemo(() => rows[tab] ?? [], [rows, tab]);

    if (authLoading) {
        return <div className="flex min-h-[60vh] items-center justify-center"><Loader2 className="h-8 w-8 animate-spin text-primary" /></div>;
    }
    if (!canUse) {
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
                <div className="flex items-center gap-3">
                    <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-primary/10 text-primary">
                        <ShieldCheck className="h-5 w-5" />
                    </div>
                    <div>
                        <h1 className="text-lg font-extrabold tracking-tight text-foreground sm:text-xl">Duyệt nội dung</h1>
                        <p className="text-xs text-muted-foreground">Hàng chờ sự kiện, chiến dịch và học bổng cần kiểm duyệt.</p>
                    </div>
                </div>
            </section>

            <div className="flex flex-wrap items-center gap-2">
                {KIND_META.map(({ type, label, icon: Icon }) => {
                    const count = (rows[type] ?? []).length;
                    return (
                        <button key={type} type="button" onClick={() => setTab(type)} aria-pressed={tab === type}
                            className={`inline-flex h-10 items-center gap-2 rounded-xl px-4 text-xs font-semibold transition-colors ${tab === type ? "bg-primary text-primary-foreground" : "border border-border bg-card text-foreground hover:bg-secondary"}`}>
                            <Icon className="h-4 w-4" /> {label} ({count})
                        </button>
                    );
                })}
                <button type="button" onClick={() => void load()} className="ml-auto inline-flex h-9 items-center gap-1.5 rounded-xl border border-border bg-card px-3 text-xs font-semibold text-foreground hover:bg-secondary">
                    Làm mới
                </button>
            </div>

            <section className="rounded-[22px] border border-border bg-card p-5 shadow-orvel sm:p-6">
                {error && (
                    <p className="mb-4 flex items-center gap-2 rounded-xl border border-destructive/30 bg-destructive/10 px-3 py-2 text-xs text-destructive">
                        <AlertTriangle className="h-3.5 w-3.5 shrink-0" /> {error}
                    </p>
                )}

                {loading ? (
                    <div className="flex justify-center py-12"><Loader2 className="h-6 w-6 animate-spin text-primary" /></div>
                ) : current.length === 0 ? (
                    <div className="rounded-xl border border-dashed border-border/80 bg-secondary/20 p-8 text-center">
                        <Check className="mx-auto h-8 w-8 text-success/60" />
                        <p className="mt-2 text-sm text-muted-foreground">Không có nội dung chờ duyệt.</p>
                    </div>
                ) : (
                    <div className="overflow-x-auto">
                        <table className="w-full min-w-[680px] text-left text-sm">
                            <thead>
                                <tr className="border-b border-border text-[11px] uppercase tracking-wider text-muted-foreground">
                                    <th className="p-3">Tiêu đề</th>
                                    <th className="p-3">Thông tin</th>
                                    <th className="p-3">Thời gian</th>
                                    <th className="p-3 text-right">ID</th>
                                </tr>
                            </thead>
                            <tbody>
                                {current.map((r) => (
                                    <tr key={r.id} className="border-b border-border/60 last:border-0 hover:bg-secondary/40">
                                        <td className="max-w-[280px] truncate p-3 font-medium text-foreground">{r.title || "—"}</td>
                                        <td className="max-w-[200px] truncate p-3 text-muted-foreground">{r.provider || r.address || "—"}</td>
                                        <td className="p-3 font-mono text-xs text-muted-foreground">{formatDate(r.start_date || r.deadline)}</td>
                                        <td className="p-3 text-right font-mono text-[11px] text-muted-foreground">{r.id.slice(0, 8)}</td>
                                    </tr>
                                ))}
                            </tbody>
                        </table>
                    </div>
                )}

                <p className="mt-4 rounded-xl border border-border/70 bg-secondary/30 px-3 py-2 text-[11px] leading-relaxed text-muted-foreground">
                    Duyệt/từ chối trực tiếp cần endpoint cập nhật trạng thái ở backend (chưa có). Hiện trang này hiển thị hàng chờ để rà soát.
                </p>
            </section>
        </div>
    );
}
