"use client";

import { useEscapeKey } from "@/src/hooks/useEscapeKey";
import { Suspense, useCallback, useEffect, useState } from "react";
import Link from "next/link";
import { useSearchParams } from "next/navigation";
import {
    AlertCircle,
    CalendarDays,
    ExternalLink,
    GraduationCap,
    Loader2,
    MapPin,
    Pencil,
    Plus,
    Trash2,
    RefreshCw,
    School as SchoolIcon,
    X,
} from "lucide-react";
import { HubTabBar } from "@/components/hubs/HubTabBar";
import ContentShell from "@/components/ui/ContentShell";
import SectionHeader from "@/components/ui/SectionHeader";
import EmptyState from "@/components/ui/EmptyState";
import { Button } from "@/components/ui/button";
import { toast } from "@/src/lib/toast";
import { useAuth } from "@/src/contexts/AuthContext";
import { authService } from "@/src/services/auth.service";
import { eventsService, type Event as EduEvent } from "@/src/services/events.service";

type Tab = "scholarships" | "events";

type ScholarshipRow = {
    id: string;
    title: string;
    provider: string;
    deadline?: string | null;
    value_amount?: number | null;
    apply_url?: string | null;
    description?: string | null;
    status?: string | null;
    location?: string | null;
};

type ScholarshipForm = {
    title: string;
    provider: string;
    deadline: string;
    value_amount: string;
    apply_url: string;
    description: string;
    status: string;
};

type EventForm = {
    title: string;
    description: string;
    type: string;
    address: string;
    start_date: string;
    end_date: string;
    capacity: string;
};

// `school` là vai trò sau khi gộp 12 → 6 (AGENTS §37, migration
// `consolidate_user_roles.sql`). Thiếu nó thì tài khoản trường thật bị chặn khỏi
// trang này ("Bạn không có quyền truy cập"). Giữ các tên cũ để DB chưa chạy
// migration vẫn hoạt động.
const ALLOWED_ROLES = [
    "school",
    "school_rep",
    "university_rep",
    "business_partner",
    "teacher",
    "moderator",
    "admin",
    "super_admin",
];

const EMPTY_SCHOLARSHIP_FORM: ScholarshipForm = {
    title: "",
    provider: "",
    deadline: "",
    value_amount: "",
    apply_url: "",
    description: "",
    status: "active",
};

const EMPTY_EVENT_FORM: EventForm = {
    title: "",
    description: "",
    type: "workshop",
    address: "",
    start_date: "",
    end_date: "",
    capacity: "100",
};

const EVENT_TYPES = [
    { value: "workshop", label: "Hội thảo / Workshop" },
    { value: "seminar", label: "Chuyên đề" },
    { value: "hackathon", label: "Cuộc thi" },
    { value: "camp", label: "Trại hè" },
];

const SCHOLARSHIP_STATUS = [
    { value: "active", label: "Đang mở" },
    { value: "pending", label: "Chờ duyệt" },
    { value: "closed", label: "Đã đóng" },
];

async function apiRequest<T = any>(path: string, init: RequestInit = {}): Promise<T> {
    const token = authService.getAccessToken();
    const response = await fetch(path, {
        ...init,
        headers: {
            "Content-Type": "application/json",
            ...(token ? { Authorization: `Bearer ${token}` } : {}),
            ...(init.headers || {}),
        },
    });
    const json = await response.json().catch(() => null);
    if (!response.ok) {
        const raw = json?.message ?? json?.error;
        const message = Array.isArray(raw) ? raw.join(", ") : raw;
        throw new Error(message || `Yêu cầu thất bại (${response.status})`);
    }
    return (json?.data ?? json) as T;
}

function fmtDate(value?: string | null): string {
    if (!value) return "Chưa xác định";
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return String(value);
    return date.toLocaleDateString("vi-VN", {
        day: "2-digit",
        month: "2-digit",
        year: "numeric",
    });
}

function fmtMoney(value?: number | null): string {
    if (value === null || value === undefined || Number.isNaN(Number(value))) return "—";
    return `${Number(value).toLocaleString("vi-VN")} đ`;
}

function toDateInput(value?: string | null): string {
    if (!value) return "";
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return "";
    return date.toISOString().slice(0, 10);
}

function toLocalInput(value?: string | null): string {
    if (!value) return "";
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return "";
    const offset = date.getTimezoneOffset() * 60_000;
    return new Date(date.getTime() - offset).toISOString().slice(0, 16);
}

function StatusPill({ status }: { status?: string | null }) {
    const key = (status || "unknown").toLowerCase();
    const tone =
        key === "active" || key === "upcoming"
            ? "bg-success/10 text-success border-success/30"
            : key === "closed" || key === "ended" || key === "cancelled"
                ? "bg-destructive/10 text-destructive border-destructive/30"
                : key === "completed"
                    ? "bg-success/10 text-success border-success/30"
                    : "bg-muted/50 text-foreground/60 border-border";
    const label =
        key === "active"
            ? "Đang mở"
            : key === "upcoming"
                ? "Sắp diễn ra"
                : key === "closed"
                    ? "Đã đóng"
                    : key === "ended"
                        ? "Đã kết thúc"
                        : key === "pending"
                            ? "Chờ duyệt"
                            : key === "draft"
                                ? "Nháp"
                                : key === "cancelled"
                                    ? "Đã huỷ"
                                    : key === "completed"
                                        ? "Hoàn thành"
                                        : status || "Chưa rõ";
    return (
        <span className={`inline-flex whitespace-nowrap rounded-md border px-2 py-1 text-[10px] font-bold uppercase tracking-wider ${tone}`}>
            {label}
        </span>
    );
}

function SchoolConsolePageInner() {
    const { user, loading: authLoading } = useAuth();
    const role = String(user?.role ?? "");
    const canManage = !!role && ALLOWED_ROLES.includes(role);
    const searchParams = useSearchParams();

    const [tab, setTab] = useState<Tab>(() => {
        const requested = searchParams.get("tab");
        return requested === "events" ? "events" : "scholarships";
    });

    useEffect(() => {
        const requested = searchParams.get("tab");
        if (requested === "events" || requested === "scholarships") {
            setTab((current) => (current === requested ? current : (requested as Tab)));
        }
    }, [searchParams]);

    const selectTab = (next: Tab) => {
        setTab(next);
        if (typeof window === "undefined") return;
        const url = new URL(window.location.href);
        url.searchParams.set("tab", next);
        window.history.replaceState(window.history.state, "", `${url.pathname}${url.search}`);
    };

    const [scholarships, setScholarships] = useState<ScholarshipRow[]>([]);
    const [events, setEvents] = useState<EduEvent[]>([]);
    const [loading, setLoading] = useState(true);
    const [loadError, setLoadError] = useState<string | null>(null);

    const [scholarshipModal, setScholarshipModal] = useState<{ mode: "create" | "edit"; id?: string } | null>(null);
    const [eventModal, setEventModal] = useState<{ mode: "create" | "edit"; id?: string } | null>(null);
    // Esc đóng modal học bổng / sự kiện (form tự viết, không dùng DetailPopup).
    useEscapeKey(!!scholarshipModal, () => setScholarshipModal(null));
    useEscapeKey(!!eventModal, () => setEventModal(null));
    const [scholarshipForm, setScholarshipForm] = useState<ScholarshipForm>(EMPTY_SCHOLARSHIP_FORM);
    const [eventForm, setEventForm] = useState<EventForm>(EMPTY_EVENT_FORM);
    const [fieldErrors, setFieldErrors] = useState<Record<string, string>>({});
    const [submitting, setSubmitting] = useState(false);

    const loadScholarships = useCallback(async () => {
        try {
            const data = await apiRequest<any>("/api/scholarships?page=1&limit=100");
            const items = Array.isArray(data) ? data : data?.items ?? [];
            setScholarships(Array.isArray(items) ? items : []);
        } catch (error: any) {
            setLoadError(error?.message || "Không tải được danh sách học bổng.");
            setScholarships([]);
        }
    }, []);

    const loadEvents = useCallback(async () => {
        try {
            const list = await eventsService.getAllEvents();
            setEvents(Array.isArray(list) ? list : []);
        } catch (error: any) {
            setLoadError(error?.message || "Không tải được danh sách sự kiện.");
            setEvents([]);
        }
    }, []);

    const loadAll = useCallback(async () => {
        if (!canManage) return;
        setLoading(true);
        setLoadError(null);
        try {
            await Promise.all([loadScholarships(), loadEvents()]);
        } finally {
            setLoading(false);
        }
    }, [canManage, loadScholarships, loadEvents]);

    useEffect(() => {
        loadAll();
    }, [loadAll]);

    const openCreateScholarship = () => {
        setFieldErrors({});
        setScholarshipForm(EMPTY_SCHOLARSHIP_FORM);
        setScholarshipModal({ mode: "create" });
    };

    const openEditScholarship = (row: ScholarshipRow) => {
        setFieldErrors({});
        setScholarshipForm({
            title: row.title || "",
            provider: row.provider || "",
            deadline: toDateInput(row.deadline),
            value_amount: row.value_amount ? String(row.value_amount) : "",
            apply_url: row.apply_url || "",
            description: row.description || "",
            status: (row.status || "active").toLowerCase(),
        });
        setScholarshipModal({ mode: "edit", id: row.id });
    };

    const handleDeleteScholarship = async (id: string, title: string) => {
        if (!window.confirm(`Xoá học bổng "${title}"?`))
            return;
        try {
            await apiRequest(`/api/scholarships/${id}`, { method: "DELETE" });
            toast.success("Đã xoá học bổng.");
            await loadScholarships();
        }
        catch (err) {
            toast.error(err instanceof Error ? err.message : "Không xoá được học bổng.");
        }
    };

    const handleDeleteEvent = async (id: string, title: string) => {
        if (!window.confirm(`Huỷ sự kiện "${title}"?`))
            return;
        try {
            await apiRequest(`/api/events/${id}`, { method: "DELETE" });
            toast.success("Đã huỷ sự kiện.");
            await loadEvents();
        }
        catch (err) {
            toast.error(err instanceof Error ? err.message : "Không huỷ được sự kiện.");
        }
    };

    const openCreateEvent = () => {
        setFieldErrors({});
        setEventForm(EMPTY_EVENT_FORM);
        setEventModal({ mode: "create" });
    };

    const openEditEvent = (event: EduEvent) => {
        setFieldErrors({});
        setEventForm({
            title: event.title || "",
            description: event.description || "",
            type: event.type || "workshop",
            address: event.address || event.location || "",
            start_date: toLocalInput(event.start_date),
            end_date: toLocalInput(event.end_date),
            capacity: event.capacity ? String(event.capacity) : "100",
        });
        setEventModal({ mode: "edit", id: event.id });
    };

    const submitScholarship = async () => {
        const errors: Record<string, string> = {};
        if (!scholarshipForm.title.trim()) errors.title = "Vui lòng nhập tên học bổng.";
        if (!scholarshipForm.provider.trim()) errors.provider = "Vui lòng nhập đơn vị cấp học bổng.";
        if (scholarshipForm.value_amount && !Number.isFinite(Number(scholarshipForm.value_amount))) {
            errors.value_amount = "Giá trị phải là một con số.";
        }
        if (scholarshipForm.apply_url && !/^https?:\/\//i.test(scholarshipForm.apply_url.trim())) {
            errors.apply_url = "Đường dẫn phải bắt đầu bằng http:// hoặc https://";
        }
        setFieldErrors(errors);
        if (Object.keys(errors).length > 0) return;

        const payload = {
            title: scholarshipForm.title.trim(),
            provider: scholarshipForm.provider.trim(),
            deadline: scholarshipForm.deadline || undefined,
            value_amount: scholarshipForm.value_amount ? Number(scholarshipForm.value_amount) : undefined,
            apply_url: scholarshipForm.apply_url.trim() || undefined,
            description: scholarshipForm.description.trim() || undefined,
            status: scholarshipForm.status || "active",
        };

        setSubmitting(true);
        try {
            if (scholarshipModal?.mode === "edit" && scholarshipModal.id) {
                await apiRequest(`/api/scholarships/${scholarshipModal.id}`, {
                    method: "PUT",
                    body: JSON.stringify(payload),
                });
                toast.success("Đã cập nhật học bổng.");
            } else {
                await apiRequest("/api/scholarships", {
                    method: "POST",
                    body: JSON.stringify(payload),
                });
                toast.success("Đã tạo học bổng mới.");
            }
            setScholarshipModal(null);
            await loadScholarships();
        } catch (error: any) {
            toast.error(error?.message || "Không lưu được học bổng.");
        } finally {
            setSubmitting(false);
        }
    };

    const submitEvent = async () => {
        const errors: Record<string, string> = {};
        if (!eventForm.title.trim()) errors.title = "Vui lòng nhập tên sự kiện.";
        if (!eventForm.description.trim()) errors.description = "Vui lòng nhập mô tả sự kiện.";
        if (!eventForm.start_date) errors.start_date = "Vui lòng chọn thời gian bắt đầu.";
        if (!eventForm.end_date) errors.end_date = "Vui lòng chọn thời gian kết thúc.";
        if (eventForm.start_date && eventForm.end_date) {
            const start = new Date(eventForm.start_date);
            const end = new Date(eventForm.end_date);
            if (Number.isFinite(start.getTime()) && Number.isFinite(end.getTime()) && end <= start) {
                errors.end_date = "Thời gian kết thúc phải sau thời gian bắt đầu.";
            }
        }
        setFieldErrors(errors);
        if (Object.keys(errors).length > 0) return;

        const payload = {
            title: eventForm.title.trim(),
            description: eventForm.description.trim(),
            type: eventForm.type,
            address: eventForm.address.trim() || undefined,
            start_date: new Date(eventForm.start_date).toISOString(),
            end_date: new Date(eventForm.end_date).toISOString(),
            capacity: Math.max(1, Number(eventForm.capacity) || 100),
        };

        setSubmitting(true);
        try {
            if (eventModal?.mode === "edit" && eventModal.id) {
                await apiRequest(`/api/events/${eventModal.id}`, {
                    method: "PUT",
                    body: JSON.stringify(payload),
                });
                toast.success("Đã cập nhật sự kiện.");
            } else {
                await eventsService.createEvent(payload);
                toast.success("Đã tạo sự kiện mới.");
            }
            setEventModal(null);
            await loadEvents();
        } catch (error: any) {
            toast.error(error?.message || "Không lưu được sự kiện.");
        } finally {
            setSubmitting(false);
        }
    };

    if (authLoading) {
        return (
            <ContentShell>
                <div className="flex items-center gap-2 text-sm text-muted-foreground">
                    <Loader2 className="h-4 w-4 animate-spin" /> Đang kiểm tra quyền truy cập…
                </div>
            </ContentShell>
        );
    }

    if (!canManage) {
        // Không hiện một trang "không có quyền" chết chóc cho học sinh: chuyển
        // họ về bảng điều khiển (kèm đăng nhập nếu chưa có tài khoản). Trang này
        // chỉ dành cho vai trò quản trị nội dung (§50.5).
        if (!user) {
            return (
                <ContentShell>
                    <div className="card-surface mx-auto max-w-md space-y-4 p-6 text-center">
                        <div className="mx-auto flex h-12 w-12 items-center justify-center rounded-xl border border-border bg-secondary text-foreground/70">
                            <SchoolIcon className="h-6 w-6" />
                        </div>
                        <h1 className="h2-section">Đăng nhập để quản lý nhà trường</h1>
                        <p className="text-sm text-foreground/55">
                            Trang Quản lý Nhà trường dành cho tài khoản đại diện trường, giảng viên hoặc quản trị viên.
                        </p>
                        <Button onClick={() => (window.location.href = "/auth/login?redirect=/school")} className="w-full">
                            Đăng nhập
                        </Button>
                    </div>
                </ContentShell>
            );
        }
        return (
            <ContentShell>
                <div className="card-surface mx-auto max-w-md space-y-4 p-6 text-center">
                    <div className="mx-auto flex h-12 w-12 items-center justify-center rounded-xl border border-border bg-secondary text-foreground/70">
                        <SchoolIcon className="h-6 w-6" />
                    </div>
                    <h1 className="h2-section">Trang dành cho nhà trường</h1>
                    <p className="text-sm text-foreground/55">
                        Tài khoản của bạn chưa được cấp quyền quản lý nhà trường. Vui lòng quay lại bảng điều khiển.
                    </p>
                    <Link href="/dashboard" className="form-button w-full px-4">
                        Về bảng điều khiển
                    </Link>
                </div>
            </ContentShell>
        );
    }

    return (
        <div className="flex min-h-dvh flex-col">
            <HubTabBar hubId="learn" />
            <ContentShell>
                <SectionHeader
                    title="Quản lý Nhà trường"
                    subtitle="Đăng và cập nhật học bổng, sự kiện của đơn vị. Dữ liệu hiển thị ngay trên trang công khai."
                    icon={SchoolIcon}
                    right={
                        <div className="flex flex-wrap items-center gap-2">
                            <Link href="/map" className="form-button px-3">
                                <MapPin className="h-4 w-4" /> Xem trên bản đồ
                            </Link>
                            <Button variant="outline" size="sm" onClick={loadAll} loading={loading}>
                                <RefreshCw className="h-4 w-4" /> Làm mới
                            </Button>
                        </div>
                    }
                />

                <div className="flex flex-wrap items-center gap-2">
                    <button
                        type="button"
                        aria-pressed={tab === "scholarships"}
                        onClick={() => selectTab("scholarships")}
                        className={`inline-flex items-center gap-2 rounded-lg border px-3 py-2 text-sm font-semibold transition-colors ${tab === "scholarships"
                                ? "border-primary bg-primary text-primary-foreground"
                                : "border-border bg-card text-foreground/70 hover:bg-muted/50"
                            }`}
                    >
                        <GraduationCap className="h-4 w-4" /> Học bổng
                        <span className="rounded-md bg-background/20 px-1.5 py-0.5 text-[10px] font-bold">
                            {scholarships.length}
                        </span>
                    </button>
                    <button
                        type="button"
                        aria-pressed={tab === "events"}
                        onClick={() => selectTab("events")}
                        className={`inline-flex items-center gap-2 rounded-lg border px-3 py-2 text-sm font-semibold transition-colors ${tab === "events"
                                ? "border-primary bg-primary text-primary-foreground"
                                : "border-border bg-card text-foreground/70 hover:bg-muted/50"
                            }`}
                    >
                        <CalendarDays className="h-4 w-4" /> Sự kiện
                        <span className="rounded-md bg-background/20 px-1.5 py-0.5 text-[10px] font-bold">
                            {events.length}
                        </span>
                    </button>
                </div>

                {loadError && (
                    <div className="flex items-start gap-2 rounded-lg border border-destructive/30 bg-destructive/10 p-3 text-sm text-destructive">
                        <AlertCircle className="mt-0.5 h-4 w-4 shrink-0" />
                        <span>{loadError}</span>
                    </div>
                )}

                {tab === "scholarships" ? (
                    <section className="card-surface overflow-hidden">
                        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-border p-4">
                            <div>
                                <h2 className="h2-section">Học bổng của trường</h2>
                                <p className="text-xs text-foreground/55">
                                    Hạn nộp để trống sẽ hiển thị “Chưa xác định” thay vì một ngày bịa.
                                </p>
                            </div>
                            <div className="flex flex-wrap items-center gap-2">
                                <Link href="/scholarships" className="form-button px-3">
                                    <ExternalLink className="h-4 w-4" /> Trang công khai
                                </Link>
                                <Button size="sm" onClick={openCreateScholarship}>
                                    <Plus className="h-4 w-4" /> Tạo học bổng
                                </Button>
                            </div>
                        </div>

                        {loading ? (
                            <div className="flex items-center gap-2 p-6 text-sm text-muted-foreground">
                                <Loader2 className="h-4 w-4 animate-spin" /> Đang tải học bổng…
                            </div>
                        ) : scholarships.length === 0 ? (
                            <EmptyState
                                icon={<GraduationCap className="h-7 w-7 text-foreground/30" />}
                                title="Chưa có học bổng nào"
                                description="Tạo học bổng đầu tiên để học sinh trong khu vực tìm thấy trên trang Học tập."
                                action={{ label: "Tạo học bổng", onClick: openCreateScholarship }}
                            />
                        ) : (
                            <div className="overflow-x-auto">
                                <table className="w-full min-w-[860px] border-collapse text-left">
                                    <thead>
                                        <tr className="bg-muted/40">
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Tên học bổng</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Đơn vị cấp</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Giá trị</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Hạn nộp</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Trạng thái</th>
                                            <th className="p-4 text-right text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Thao tác</th>
                                        </tr>
                                    </thead>
                                    <tbody className="divide-y divide-border">
                                        {scholarships.map((row) => (
                                            <tr key={row.id} className="transition-colors hover:bg-muted/30">
                                                <td className="p-4">
                                                    <p className="line-clamp-1 text-sm font-semibold text-foreground">{row.title}</p>
                                                    {row.apply_url && (
                                                        <a
                                                            href={row.apply_url}
                                                            target="_blank"
                                                            rel="noopener noreferrer"
                                                            className="inline-flex items-center gap-1 text-[11px] text-foreground/70 hover:text-foreground hover:underline"
                                                        >
                                                            Nguồn chính thức <ExternalLink className="h-3 w-3" />
                                                        </a>
                                                    )}
                                                </td>
                                                <td className="p-4 text-sm text-foreground/70">{row.provider || "—"}</td>
                                                <td className="p-4 whitespace-nowrap text-sm text-foreground/70">{fmtMoney(row.value_amount)}</td>
                                                <td className="p-4 whitespace-nowrap text-sm text-foreground/70">{fmtDate(row.deadline)}</td>
                                                <td className="p-4"><StatusPill status={row.status} /></td>
                                                <td className="p-4 text-right">
                                                    <div className="flex justify-end gap-2">
                                                        <Button variant="outline" size="sm" onClick={() => openEditScholarship(row)}>
                                                            <Pencil className="h-3.5 w-3.5" /> Sửa
                                                        </Button>
                                                        <Button variant="outline" size="sm" onClick={() => handleDeleteScholarship(row.id, row.title)} aria-label={`Xoá ${row.title}`}>
                                                            <Trash2 className="h-3.5 w-3.5 text-destructive" />
                                                        </Button>
                                                    </div>
                                                </td>
                                            </tr>
                                        ))}
                                    </tbody>
                                </table>
                            </div>
                        )}
                    </section>
                ) : (
                    <section className="card-surface overflow-hidden">
                        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-border p-4">
                            <div>
                                <h2 className="h2-section">Sự kiện của trường</h2>
                                <p className="text-xs text-foreground/55">
                                    Sự kiện cần ngày bắt đầu và kết thúc thật — không có ngày thì không tạo.
                                </p>
                            </div>
                            <div className="flex flex-wrap items-center gap-2">
                                <Link href="/events" className="form-button px-3">
                                    <ExternalLink className="h-4 w-4" /> Trang công khai
                                </Link>
                                <Button size="sm" onClick={openCreateEvent}>
                                    <Plus className="h-4 w-4" /> Tạo sự kiện
                                </Button>
                            </div>
                        </div>

                        {loading ? (
                            <div className="flex items-center gap-2 p-6 text-sm text-muted-foreground">
                                <Loader2 className="h-4 w-4 animate-spin" /> Đang tải sự kiện…
                            </div>
                        ) : events.length === 0 ? (
                            <EmptyState
                                icon={<CalendarDays className="h-7 w-7 text-foreground/30" />}
                                title="Chưa có sự kiện nào"
                                description="Tạo sự kiện đầu tiên để học sinh đăng ký tham gia."
                                action={{ label: "Tạo sự kiện", onClick: openCreateEvent }}
                            />
                        ) : (
                            <div className="overflow-x-auto">
                                <table className="w-full min-w-[860px] border-collapse text-left">
                                    <thead>
                                        <tr className="bg-muted/40">
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Tên sự kiện</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Địa điểm</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Bắt đầu</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Kết thúc</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Trạng thái</th>
                                            <th className="p-4 text-right text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Thao tác</th>
                                        </tr>
                                    </thead>
                                    <tbody className="divide-y divide-border">
                                        {events.map((event) => (
                                            <tr key={event.id} className="transition-colors hover:bg-muted/30">
                                                <td className="p-4">
                                                    <p className="line-clamp-1 text-sm font-semibold text-foreground">{event.title}</p>
                                                    <p className="text-[11px] text-foreground/50">
                                                        {event.registered_count ?? 0}/{event.capacity ?? "—"} đã đăng ký
                                                    </p>
                                                </td>
                                                <td className="p-4 text-sm text-foreground/70">
                                                    <span className="line-clamp-1">{event.location || event.address || "—"}</span>
                                                </td>
                                                <td className="p-4 whitespace-nowrap text-sm text-foreground/70">{fmtDate(event.start_date)}</td>
                                                <td className="p-4 whitespace-nowrap text-sm text-foreground/70">{fmtDate(event.end_date)}</td>
                                                <td className="p-4"><StatusPill status={event.status} /></td>
                                                <td className="p-4 text-right">
                                                    <div className="flex justify-end gap-2">
                                                        <Button variant="outline" size="sm" onClick={() => openEditEvent(event)}>
                                                            <Pencil className="h-3.5 w-3.5" /> Sửa
                                                        </Button>
                                                        <Button variant="outline" size="sm" onClick={() => handleDeleteEvent(event.id, event.title)} aria-label={`Huỷ ${event.title}`}>
                                                            <Trash2 className="h-3.5 w-3.5 text-destructive" />
                                                        </Button>
                                                    </div>
                                                </td>
                                            </tr>
                                        ))}
                                    </tbody>
                                </table>
                            </div>
                        )}
                    </section>
                )}
            </ContentShell>

            {scholarshipModal && (
                <div className="fixed inset-0 z-modal flex items-center justify-center bg-background/80 p-4 backdrop-blur-sm">
                    <div className="max-h-[90dvh] w-full max-w-lg overflow-y-auto rounded-xl border border-border bg-card p-6">
                        <div className="mb-4 flex items-start justify-between gap-3">
                            <div>
                                <h3 className="text-lg font-bold">
                                    {scholarshipModal.mode === "edit" ? "Sửa học bổng" : "Tạo học bổng"}
                                </h3>
                                <p className="text-xs text-foreground/55">Chỉ điền thông tin có thật — không có ngày thì để trống.</p>
                            </div>
                            <button
                                type="button"
                                aria-label="Đóng"
                                onClick={() => setScholarshipModal(null)}
                                className="rounded-lg p-1 hover:bg-muted"
                            >
                                <X className="h-5 w-5" />
                            </button>
                        </div>

                        <form
                            onSubmit={(e) => {
                                e.preventDefault();
                                submitScholarship();
                            }}
                            className="space-y-4"
                        >
                            <div>
                                <label htmlFor="sch-title" className="mb-1 block text-sm font-medium">Tên học bổng *</label>
                                <input
                                    id="sch-title"
                                    className="form-input"
                                    value={scholarshipForm.title}
                                    onChange={(e) => setScholarshipForm({ ...scholarshipForm, title: e.target.value })}
                                    placeholder="Ví dụ: Học bổng DNTU 2027"
                                />
                                {fieldErrors.title && <p className="mt-1 text-xs text-destructive">{fieldErrors.title}</p>}
                            </div>

                            <div>
                                <label htmlFor="sch-provider" className="mb-1 block text-sm font-medium">Đơn vị cấp *</label>
                                <input
                                    id="sch-provider"
                                    className="form-input"
                                    value={scholarshipForm.provider}
                                    onChange={(e) => setScholarshipForm({ ...scholarshipForm, provider: e.target.value })}
                                    placeholder="Trường Đại học Công nghệ Đồng Nai"
                                />
                                {fieldErrors.provider && <p className="mt-1 text-xs text-destructive">{fieldErrors.provider}</p>}
                            </div>

                            <div className="grid gap-4 sm:grid-cols-2">
                                <div>
                                    <label htmlFor="sch-deadline" className="mb-1 block text-sm font-medium">Hạn nộp</label>
                                    <input
                                        id="sch-deadline"
                                        type="date"
                                        className="form-input"
                                        value={scholarshipForm.deadline}
                                        onChange={(e) => setScholarshipForm({ ...scholarshipForm, deadline: e.target.value })}
                                    />
                                </div>
                                <div>
                                    <label htmlFor="sch-value" className="mb-1 block text-sm font-medium">Giá trị (VND)</label>
                                    <input
                                        id="sch-value"
                                        type="number"
                                        min={0}
                                        className="form-input"
                                        value={scholarshipForm.value_amount}
                                        onChange={(e) => setScholarshipForm({ ...scholarshipForm, value_amount: e.target.value })}
                                        placeholder="50000000"
                                    />
                                    {fieldErrors.value_amount && <p className="mt-1 text-xs text-destructive">{fieldErrors.value_amount}</p>}
                                </div>
                            </div>

                            <div>
                                <label htmlFor="sch-url" className="mb-1 block text-sm font-medium">Link nộp hồ sơ</label>
                                <input
                                    id="sch-url"
                                    type="url"
                                    className="form-input"
                                    value={scholarshipForm.apply_url}
                                    onChange={(e) => setScholarshipForm({ ...scholarshipForm, apply_url: e.target.value })}
                                    placeholder="https://..."
                                />
                                {fieldErrors.apply_url && <p className="mt-1 text-xs text-destructive">{fieldErrors.apply_url}</p>}
                            </div>

                            <div>
                                <label htmlFor="sch-status" className="mb-1 block text-sm font-medium">Trạng thái</label>
                                <select
                                    id="sch-status"
                                    className="form-select"
                                    value={scholarshipForm.status}
                                    onChange={(e) => setScholarshipForm({ ...scholarshipForm, status: e.target.value })}
                                >
                                    {SCHOLARSHIP_STATUS.map((option) => (
                                        <option key={option.value} value={option.value}>{option.label}</option>
                                    ))}
                                </select>
                            </div>

                            <div>
                                <label htmlFor="sch-desc" className="mb-1 block text-sm font-medium">Mô tả</label>
                                <textarea
                                    id="sch-desc"
                                    rows={4}
                                    className="form-textarea"
                                    value={scholarshipForm.description}
                                    onChange={(e) => setScholarshipForm({ ...scholarshipForm, description: e.target.value })}
                                    placeholder="Điều kiện, đối tượng, quyền lợi…"
                                />
                            </div>

                            <div className="mt-6 flex gap-3">
                                <button
                                    type="button"
                                    onClick={() => setScholarshipModal(null)}
                                    className="flex-1 rounded-lg border border-border bg-background px-4 py-2 text-sm font-medium hover:bg-muted"
                                >
                                    Hủy
                                </button>
                                <Button type="submit" className="flex-1" loading={submitting} loadingText="Đang lưu…">
                                    {scholarshipModal.mode === "edit" ? "Lưu thay đổi" : "Tạo học bổng"}
                                </Button>
                            </div>
                        </form>
                    </div>
                </div>
            )}

            {eventModal && (
                <div className="fixed inset-0 z-modal flex items-center justify-center bg-background/80 p-4 backdrop-blur-sm">
                    <div className="max-h-[90dvh] w-full max-w-lg overflow-y-auto rounded-xl border border-border bg-card p-6">
                        <div className="mb-4 flex items-start justify-between gap-3">
                            <div>
                                <h3 className="text-lg font-bold">
                                    {eventModal.mode === "edit" ? "Sửa sự kiện" : "Tạo sự kiện"}
                                </h3>
                                <p className="text-xs text-foreground/55">Ngày kết thúc phải sau ngày bắt đầu.</p>
                            </div>
                            <button
                                type="button"
                                aria-label="Đóng"
                                onClick={() => setEventModal(null)}
                                className="rounded-lg p-1 hover:bg-muted"
                            >
                                <X className="h-5 w-5" />
                            </button>
                        </div>

                        <form
                            onSubmit={(e) => {
                                e.preventDefault();
                                submitEvent();
                            }}
                            className="space-y-4"
                        >
                            <div>
                                <label htmlFor="ev-title" className="mb-1 block text-sm font-medium">Tên sự kiện *</label>
                                <input
                                    id="ev-title"
                                    className="form-input"
                                    value={eventForm.title}
                                    onChange={(e) => setEventForm({ ...eventForm, title: e.target.value })}
                                    placeholder="Ngày hội tư vấn tuyển sinh 2027"
                                />
                                {fieldErrors.title && <p className="mt-1 text-xs text-destructive">{fieldErrors.title}</p>}
                            </div>

                            <div>
                                <label htmlFor="ev-desc" className="mb-1 block text-sm font-medium">Mô tả *</label>
                                <textarea
                                    id="ev-desc"
                                    rows={3}
                                    className="form-textarea"
                                    value={eventForm.description}
                                    onChange={(e) => setEventForm({ ...eventForm, description: e.target.value })}
                                    placeholder="Nội dung, đối tượng tham gia…"
                                />
                                {fieldErrors.description && <p className="mt-1 text-xs text-destructive">{fieldErrors.description}</p>}
                            </div>

                            <div className="grid gap-4 sm:grid-cols-2">
                                <div>
                                    <label htmlFor="ev-type" className="mb-1 block text-sm font-medium">Loại sự kiện</label>
                                    <select
                                        id="ev-type"
                                        className="form-select"
                                        value={eventForm.type}
                                        onChange={(e) => setEventForm({ ...eventForm, type: e.target.value })}
                                    >
                                        {EVENT_TYPES.map((option) => (
                                            <option key={option.value} value={option.value}>{option.label}</option>
                                        ))}
                                    </select>
                                </div>
                                <div>
                                    <label htmlFor="ev-capacity" className="mb-1 block text-sm font-medium">Số chỗ</label>
                                    <input
                                        id="ev-capacity"
                                        type="number"
                                        min={1}
                                        className="form-input"
                                        value={eventForm.capacity}
                                        onChange={(e) => setEventForm({ ...eventForm, capacity: e.target.value })}
                                    />
                                </div>
                            </div>

                            <div>
                                <label htmlFor="ev-address" className="mb-1 block text-sm font-medium">Địa điểm</label>
                                <input
                                    id="ev-address"
                                    className="form-input"
                                    value={eventForm.address}
                                    onChange={(e) => setEventForm({ ...eventForm, address: e.target.value })}
                                    placeholder="Số 1, đường Trấn Biên, Biên Hòa, Đồng Nai"
                                />
                            </div>

                            <div className="grid gap-4 sm:grid-cols-2">
                                <div>
                                    <label htmlFor="ev-start" className="mb-1 block text-sm font-medium">Bắt đầu *</label>
                                    <input
                                        id="ev-start"
                                        type="datetime-local"
                                        className="form-input"
                                        value={eventForm.start_date}
                                        onChange={(e) => setEventForm({ ...eventForm, start_date: e.target.value })}
                                    />
                                    {fieldErrors.start_date && <p className="mt-1 text-xs text-destructive">{fieldErrors.start_date}</p>}
                                </div>
                                <div>
                                    <label htmlFor="ev-end" className="mb-1 block text-sm font-medium">Kết thúc *</label>
                                    <input
                                        id="ev-end"
                                        type="datetime-local"
                                        className="form-input"
                                        value={eventForm.end_date}
                                        onChange={(e) => setEventForm({ ...eventForm, end_date: e.target.value })}
                                    />
                                    {fieldErrors.end_date && <p className="mt-1 text-xs text-destructive">{fieldErrors.end_date}</p>}
                                </div>
                            </div>

                            <div className="mt-6 flex gap-3">
                                <button
                                    type="button"
                                    onClick={() => setEventModal(null)}
                                    className="flex-1 rounded-lg border border-border bg-background px-4 py-2 text-sm font-medium hover:bg-muted"
                                >
                                    Hủy
                                </button>
                                <Button type="submit" className="flex-1" loading={submitting} loadingText="Đang lưu…">
                                    {eventModal.mode === "edit" ? "Lưu thay đổi" : "Tạo sự kiện"}
                                </Button>
                            </div>
                        </form>
                    </div>
                </div>
            )}
        </div>
    );
}

export default function SchoolConsolePage() {
    return (
        <Suspense fallback={<div className="flex min-h-[60vh] items-center justify-center"><Loader2 className="h-8 w-8 animate-spin text-muted-foreground" /></div>}>
            <SchoolConsolePageInner />
        </Suspense>
    );
}
