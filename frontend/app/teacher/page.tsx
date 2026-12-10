"use client";

import { useEscapeKey } from "@/src/hooks/useEscapeKey";
import { Suspense, useCallback, useEffect, useState } from "react";
import Link from "next/link";
import { useSearchParams } from "next/navigation";
import {
    AlertCircle,
    BookOpen,
    CalendarDays,
    CalendarPlus,
    CheckCircle2,
    Clock,
    ExternalLink,
    Loader2,
    PenLine,
    Plus,
    RefreshCw,
    Trash2,
    UserRound,
    X,
} from "lucide-react";
import { HubTabBar } from "@/components/hubs/HubTabBar";
import ContentShell from "@/components/ui/ContentShell";
import SectionHeader from "@/components/ui/SectionHeader";
import { RoleConsoleStrip } from "@/components/ui/RoleConsoleStrip";
import EmptyState from "@/components/ui/EmptyState";
import { Button } from "@/components/ui/button";
import { toast } from "@/src/lib/toast";
import { useAuth } from "@/src/contexts/AuthContext";
import { authService } from "@/src/services/auth.service";
import { libraryService } from "@/src/services/library.service";
import { mentorService } from "@/src/services/mentor.service";

type Tab = "materials" | "mentoring";

type MaterialRow = {
    id: string;
    title: string;
    description?: string | null;
    type?: string | null;
    subject?: string | null;
    grade?: string | null;
    file_url?: string | null;
    thumbnail_url?: string | null;
    download_count?: number | null;
    view_count?: number | null;
    status?: string | null;
    author_id?: string | null;
    created_at?: string | null;
};

type BookingRow = {
    id: string;
    mentor_id: string;
    student_id: string;
    slot_start: string;
    slot_end: string;
    status: string;
    mentor_name?: string | null;
    student_name?: string | null;
};

type AvailabilityRow = {
    id: string;
    day_of_week: number;
    start_time: string;
    end_time: string;
    is_active?: boolean;
};

type MaterialForm = {
    title: string;
    description: string;
    type: string;
    subject: string;
    grade: string;
    file_url: string;
};

type AvailabilityForm = {
    day_of_week: string;
    start_time: string;
    end_time: string;
};

const ALLOWED_ROLES = ["teacher", "mentor", "school", "moderator", "admin", "super_admin"];

const MATERIAL_TYPES = [
    { value: "article", label: "Bài viết" },
    { value: "pdf", label: "PDF" },
    { value: "video", label: "Video" },
    { value: "book", label: "Sách" },
];

const SUBJECTS = [
    "Toán",
    "Ngữ văn",
    "Tiếng Anh",
    "Vật lý",
    "Hoá học",
    "Sinh học",
    "Tin học",
    "Lịch sử",
    "Địa lý",
    "Kỹ năng mềm",
];

const DAY_LABELS = ["Chủ nhật", "Thứ hai", "Thứ ba", "Thứ tư", "Thứ năm", "Thứ sáu", "Thứ bảy"];

const BOOKING_STATUS_LABELS: Record<string, string> = {
    pending: "Chờ xác nhận",
    confirmed: "Đã xác nhận",
    completed: "Đã hoàn thành",
    cancelled: "Đã huỷ",
};

const NEXT_ACTIONS: Record<string, { value: string; label: string }[]> = {
    pending: [
        { value: "confirmed", label: "Xác nhận" },
        { value: "cancelled", label: "Huỷ" },
    ],
    confirmed: [
        { value: "completed", label: "Hoàn thành" },
        { value: "cancelled", label: "Huỷ" },
    ],
};

const EMPTY_MATERIAL_FORM: MaterialForm = {
    title: "",
    description: "",
    type: "article",
    subject: "",
    grade: "",
    file_url: "",
};

const EMPTY_AVAILABILITY_FORM: AvailabilityForm = {
    day_of_week: "1",
    start_time: "08:00",
    end_time: "10:00",
};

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

function fmtDateTime(value?: string | null): string {
    if (!value) return "—";
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return String(value);
    return date.toLocaleString("vi-VN", {
        day: "2-digit",
        month: "2-digit",
        year: "numeric",
        hour: "2-digit",
        minute: "2-digit",
    });
}

function isUpcoming(value?: string | null): boolean {
    if (!value) return false;
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return false;
    return date.getTime() >= Date.now() - 3_600_000;
}

function BookingStatusPill({ status }: { status: string }) {
    const key = (status || "").toLowerCase();
    const tone =
        key === "confirmed"
            ? "bg-success/10 text-success border-success/30"
            : key === "completed"
                ? "bg-success/10 text-success border-success/30"
                : key === "cancelled"
                    ? "bg-destructive/10 text-destructive border-destructive/30"
                    : "bg-muted/50 text-foreground/60 border-border";
    return (
        <span className={`inline-flex whitespace-nowrap rounded-md border px-2 py-1 text-[10px] font-bold uppercase tracking-wider ${tone}`}>
            {BOOKING_STATUS_LABELS[key] || status}
        </span>
    );
}

function TeacherConsolePageInner() {
    const { user, loading: authLoading } = useAuth();
    const role = String(user?.role ?? "");
    const canManage = !!role && ALLOWED_ROLES.includes(role);
    const searchParams = useSearchParams();

    const [tab, setTab] = useState<Tab>(() => {
        const requested = searchParams.get("tab");
        return requested === "mentoring" ? "mentoring" : "materials";
    });

    useEffect(() => {
        const requested = searchParams.get("tab");
        if (requested === "mentoring" || requested === "materials") {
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

    const [materials, setMaterials] = useState<MaterialRow[]>([]);
    const [bookings, setBookings] = useState<BookingRow[]>([]);
    const [availabilities, setAvailabilities] = useState<AvailabilityRow[]>([]);
    const [loading, setLoading] = useState(true);
    const [loadError, setLoadError] = useState<string | null>(null);

    const [materialModal, setMaterialModal] = useState(false);

    useEscapeKey(materialModal, () => setMaterialModal(false));
    const [materialForm, setMaterialForm] = useState<MaterialForm>(EMPTY_MATERIAL_FORM);
    const [materialErrors, setMaterialErrors] = useState<Record<string, string>>({});
    const [submittingMaterial, setSubmittingMaterial] = useState(false);
    const [deletingMaterialId, setDeletingMaterialId] = useState<string | null>(null);

    const [availabilityForm, setAvailabilityForm] = useState<AvailabilityForm>(EMPTY_AVAILABILITY_FORM);
    const [availabilityError, setAvailabilityError] = useState<string | null>(null);
    const [submittingAvailability, setSubmittingAvailability] = useState(false);
    const [updatingBookingId, setUpdatingBookingId] = useState<string | null>(null);

    const loadMaterials = useCallback(async () => {
        try {
            const response: any = await libraryService.searchMaterials("", undefined, undefined, 1, 50);
            const items = response?.data?.items ?? response?.items ?? response ?? [];
            setMaterials(Array.isArray(items) ? items : []);
        } catch (error: any) {
            setLoadError(error?.message || "Không tải được học liệu.");
            setMaterials([]);
        }
    }, []);

    const loadBookings = useCallback(async () => {
        try {
            const data: any = await mentorService.getMyBookings();
            const items = data?.bookings ?? data?.items ?? data ?? [];
            setBookings(Array.isArray(items) ? items : []);
        } catch (error: any) {
            setLoadError(error?.message || "Không tải được lịch mentoring.");
            setBookings([]);
        }
    }, []);

    const loadAvailabilities = useCallback(async () => {
        try {
            const data: any = await apiRequest("/api/mentoring/me/availability");
            const items = data?.availabilities ?? data?.items ?? data ?? [];
            setAvailabilities(Array.isArray(items) ? items : []);
        } catch {
            setAvailabilities([]);
        }
    }, []);

    const loadAll = useCallback(async () => {
        if (!canManage) return;
        setLoading(true);
        setLoadError(null);
        try {
            await Promise.all([loadMaterials(), loadBookings(), loadAvailabilities()]);
        } finally {
            setLoading(false);
        }
    }, [canManage, loadMaterials, loadBookings, loadAvailabilities]);

    useEffect(() => {
        loadAll();
    }, [loadAll]);

    const openMaterialModal = () => {
        setMaterialErrors({});
        setMaterialForm(EMPTY_MATERIAL_FORM);
        setMaterialModal(true);
    };

    const submitMaterial = async () => {
        const errors: Record<string, string> = {};
        if (!materialForm.title.trim()) errors.title = "Vui lòng nhập tên học liệu.";
        if (materialForm.file_url && !/^https?:\/\//i.test(materialForm.file_url.trim())) {
            errors.file_url = "Đường dẫn phải bắt đầu bằng http:// hoặc https://";
        }
        setMaterialErrors(errors);
        if (Object.keys(errors).length > 0) return;

        const payload = {
            title: materialForm.title.trim(),
            description: materialForm.description.trim() || undefined,
            type: materialForm.type,
            subject: materialForm.subject.trim() || undefined,
            grade: materialForm.grade.trim() || undefined,
            file_url: materialForm.file_url.trim() || undefined,
        };

        setSubmittingMaterial(true);
        try {
            await apiRequest("/api/library/resources", {
                method: "POST",
                body: JSON.stringify(payload),
            });
            toast.success("Đã đăng học liệu mới.");
            setMaterialModal(false);
            await loadMaterials();
        } catch (error: any) {
            toast.error(error?.message || "Không đăng được học liệu.");
        } finally {
            setSubmittingMaterial(false);
        }
    };

    const handleDeleteMaterial = async (material: { id: string; title?: string | null }) => {
        if (!window.confirm(`Xoá học liệu "${material.title || "này"}"?`)) return;
        setDeletingMaterialId(material.id);
        try {
            await libraryService.deleteMaterial(material.id);
            toast.success("Đã xoá học liệu.");
            await loadMaterials();
        } catch (error: any) {
            toast.error(error?.message || "Không xoá được học liệu.");
        } finally {
            setDeletingMaterialId(null);
        }
    };

    const submitAvailability = async () => {
        if (!availabilityForm.start_time || !availabilityForm.end_time) {
            setAvailabilityError("Vui lòng nhập giờ bắt đầu và kết thúc.");
            return;
        }
        if (availabilityForm.start_time >= availabilityForm.end_time) {
            setAvailabilityError("Giờ kết thúc phải sau giờ bắt đầu.");
            return;
        }
        setAvailabilityError(null);
        setSubmittingAvailability(true);
        try {
            await apiRequest("/api/mentoring/availability", {
                method: "POST",
                body: JSON.stringify({
                    day_of_week: Number(availabilityForm.day_of_week),
                    start_time: availabilityForm.start_time,
                    end_time: availabilityForm.end_time,
                }),
            });
            toast.success("Đã thêm khung giờ rảnh.");
            setAvailabilityForm(EMPTY_AVAILABILITY_FORM);
            await loadAvailabilities();
        } catch (error: any) {
            setAvailabilityError(error?.message || "Không thêm được khung giờ rảnh.");
            toast.error(error?.message || "Không thêm được khung giờ rảnh.");
        } finally {
            setSubmittingAvailability(false);
        }
    };

    const changeBookingStatus = async (booking: BookingRow, status: string) => {
        setUpdatingBookingId(booking.id);
        try {
            await mentorService.updateBookingStatus(booking.id, status);
            toast.success(`Đã chuyển buổi hẹn sang “${BOOKING_STATUS_LABELS[status] || status}”.`);
            await loadBookings();
        } catch (error: any) {
            toast.error(error?.message || "Không cập nhật được trạng thái buổi hẹn.");
        } finally {
            setUpdatingBookingId(null);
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
        return (
            <ContentShell>
                <div className="card-surface mx-auto max-w-xl space-y-4 p-6 text-center">
                    <div className="mx-auto flex h-12 w-12 items-center justify-center rounded-xl border border-border bg-secondary text-foreground/70">
                        <UserRound className="h-6 w-6" />
                    </div>
                    <h1 className="h2-section">Bạn không có quyền truy cập trang này.</h1>
                    <p className="text-sm text-foreground/55">
                        Không gian Giảng viên dành cho tài khoản giảng viên, mentor hoặc quản trị viên.
                        {!user ? " Bạn cần đăng nhập trước." : ""}
                    </p>
                    <div className="flex flex-wrap items-center justify-center gap-2">
                        <Button onClick={() => (window.location.href = "/auth/login?redirect=/teacher")}>
                            Đăng nhập
                        </Button>
                        <Link href="/dashboard" className="form-button px-4">
                            Về bảng điều khiển
                        </Link>
                    </div>
                </div>
            </ContentShell>
        );
    }

    const upcomingBookings = bookings.filter((booking) =>
        booking.status !== "cancelled" && booking.status !== "completed" && isUpcoming(booking.slot_start),
    );
    const pastBookings = bookings.filter(
        (booking) => !upcomingBookings.some((item) => item.id === booking.id),
    );

    return (
        <div className="flex min-h-dvh flex-col">
            <HubTabBar hubId="learn" />
            <ContentShell>
                <SectionHeader
                    title="Không gian Giảng viên"
                    subtitle="Đăng học liệu lên thư viện và quản lý lịch mentoring của bạn."
                    icon={BookOpen}
                    right={
                        <Button variant="outline" size="sm" onClick={loadAll} loading={loading}>
                            <RefreshCw className="h-4 w-4" /> Làm mới
                        </Button>
                    }
                />

                <RoleConsoleStrip
                    icon={BookOpen}
                    tone="info"
                    roleLabel="Giảng viên"
                    summary="Bạn đang quản lý học liệu và lịch mentoring trên EduMap."
                    chips={[
                        { label: "học liệu", value: String(materials.length) },
                        { label: "buổi mentoring", value: String(bookings.length) },
                    ]}
                />

                <div className="flex flex-wrap items-center gap-2">
                    <button
                        type="button"
                        aria-pressed={tab === "materials"}
                        onClick={() => selectTab("materials")}
                        className={`inline-flex items-center gap-2 rounded-lg border px-3 py-2 text-sm font-semibold transition-colors ${tab === "materials"
                                ? "border-primary bg-primary text-primary-foreground"
                                : "border-border bg-card text-foreground/70 hover:bg-muted/50"
                            }`}
                    >
                        <BookOpen className="h-4 w-4" /> Học liệu
                        <span className="rounded-md bg-background/20 px-1.5 py-0.5 text-[10px] font-bold">
                            {materials.length}
                        </span>
                    </button>
                    <button
                        type="button"
                        aria-pressed={tab === "mentoring"}
                        onClick={() => selectTab("mentoring")}
                        className={`inline-flex items-center gap-2 rounded-lg border px-3 py-2 text-sm font-semibold transition-colors ${tab === "mentoring"
                                ? "border-primary bg-primary text-primary-foreground"
                                : "border-border bg-card text-foreground/70 hover:bg-muted/50"
                            }`}
                    >
                        <CalendarDays className="h-4 w-4" /> Mentoring
                        <span className="rounded-md bg-background/20 px-1.5 py-0.5 text-[10px] font-bold">
                            {upcomingBookings.length}
                        </span>
                    </button>
                </div>

                {loadError && (
                    <div className="flex items-start gap-2 rounded-lg border border-destructive/30 bg-destructive/10 p-3 text-sm text-destructive">
                        <AlertCircle className="mt-0.5 h-4 w-4 shrink-0" />
                        <span>{loadError}</span>
                    </div>
                )}

                {tab === "materials" ? (
                    <section className="card-surface overflow-hidden">
                        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-border p-4">
                            <div>
                                <h2 className="h2-section">Học liệu của tôi</h2>
                                <p className="text-xs text-foreground/55">
                                    Học liệu mới được lưu ở trạng thái nháp và cần kiểm duyệt trước khi công khai.
                                </p>
                            </div>
                            <div className="flex flex-wrap items-center gap-2">
                                <Link href="/library" className="form-button px-3">
                                    <ExternalLink className="h-4 w-4" /> Thư viện
                                </Link>
                                <Button size="sm" onClick={openMaterialModal}>
                                    <Plus className="h-4 w-4" /> Đăng học liệu
                                </Button>
                            </div>
                        </div>

                        {loading ? (
                            <div className="flex items-center gap-2 p-6 text-sm text-muted-foreground">
                                <Loader2 className="h-4 w-4 animate-spin" /> Đang tải học liệu…
                            </div>
                        ) : materials.length === 0 ? (
                            <EmptyState
                                icon={<BookOpen className="h-7 w-7 text-foreground/30" />}
                                title="Chưa có học liệu nào"
                                description="Đăng tài liệu đầu tiên để chia sẻ với học sinh."
                                action={{ label: "Đăng học liệu", onClick: openMaterialModal }}
                            />
                        ) : (
                            <div className="overflow-x-auto">
                                <table className="w-full min-w-[820px] border-collapse text-left">
                                    <thead>
                                        <tr className="bg-muted/40">
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Tên học liệu</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Môn</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Loại</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Lượt xem</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Trạng thái</th>
                                            <th className="p-4 text-right text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Thao tác</th>
                                        </tr>
                                    </thead>
                                    <tbody className="divide-y divide-border">
                                        {materials.map((material) => (
                                            <tr key={material.id} className="transition-colors hover:bg-muted/30">
                                                <td className="p-4">
                                                    <p className="line-clamp-1 text-sm font-semibold text-foreground">{material.title}</p>
                                                    {material.description && (
                                                        <p className="line-clamp-1 text-[11px] text-foreground/50">{material.description}</p>
                                                    )}
                                                </td>
                                                <td className="p-4 text-sm text-foreground/70">{material.subject || "—"}</td>
                                                <td className="p-4 text-sm text-foreground/70">{material.type || "—"}</td>
                                                <td className="p-4 whitespace-nowrap text-sm text-foreground/70">
                                                    {material.view_count ?? 0}
                                                </td>
                                                <td className="p-4">
                                                    <span className="inline-flex whitespace-nowrap rounded-md border border-border bg-muted/50 px-2 py-1 text-[10px] font-bold uppercase tracking-wider text-foreground/60">
                                                        {material.status || "—"}
                                                    </span>
                                                </td>
                                                <td className="p-4 text-right">
                                                    <div className="flex items-center justify-end gap-2">
                                                        {material.file_url ? (
                                                            <a
                                                                href={material.file_url}
                                                                target="_blank"
                                                                rel="noopener noreferrer"
                                                                className="inline-flex items-center gap-1 text-sm text-foreground/70 hover:text-foreground hover:underline"
                                                            >
                                                                Mở <ExternalLink className="h-3.5 w-3.5" />
                                                            </a>
                                                        ) : (
                                                            <span className="text-sm text-foreground/40">—</span>
                                                        )}
                                                        <button
                                                            type="button"
                                                            onClick={() => void handleDeleteMaterial(material)}
                                                            disabled={deletingMaterialId === material.id}
                                                            aria-label={`Xoá học liệu ${material.title}`}
                                                            title="Xoá học liệu"
                                                            className="rounded-lg border border-border p-1.5 text-destructive transition-colors hover:bg-destructive/10 disabled:opacity-50"
                                                        >
                                                            {deletingMaterialId === material.id
                                                                ? <Loader2 className="h-3.5 w-3.5 animate-spin" />
                                                                : <Trash2 className="h-3.5 w-3.5" />}
                                                        </button>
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
                    <div className="space-y-6">
                        <section className="card-surface overflow-hidden">
                            <div className="flex flex-wrap items-center justify-between gap-3 border-b border-border p-4">
                                <div>
                                    <h2 className="h2-section">Buổi mentoring sắp tới</h2>
                                    <p className="text-xs text-foreground/55">
                                        Chỉ những trạng thái backend cho phép mới hiện nút thao tác.
                                    </p>
                                </div>
                                <Link href="/mentor" className="form-button px-3">
                                    <ExternalLink className="h-4 w-4" /> Trang Cố vấn
                                </Link>
                            </div>

                            {loading ? (
                                <div className="flex items-center gap-2 p-6 text-sm text-muted-foreground">
                                    <Loader2 className="h-4 w-4 animate-spin" /> Đang tải lịch hẹn…
                                </div>
                            ) : upcomingBookings.length === 0 ? (
                                <EmptyState
                                    icon={<CalendarDays className="h-7 w-7 text-foreground/30" />}
                                    title="Chưa có buổi mentoring sắp tới"
                                    description="Khi học sinh đặt lịch, buổi hẹn sẽ hiện ở đây để bạn xác nhận."
                                />
                            ) : (
                                <div className="overflow-x-auto">
                                    <table className="w-full min-w-[880px] border-collapse text-left">
                                        <thead>
                                            <tr className="bg-muted/40">
                                                <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Học sinh</th>
                                                <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Bắt đầu</th>
                                                <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Kết thúc</th>
                                                <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Trạng thái</th>
                                                <th className="p-4 text-right text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Thao tác</th>
                                            </tr>
                                        </thead>
                                        <tbody className="divide-y divide-border">
                                            {upcomingBookings.map((booking) => {
                                                const actions = NEXT_ACTIONS[(booking.status || "").toLowerCase()] || [];
                                                return (
                                                    <tr key={booking.id} className="transition-colors hover:bg-muted/30">
                                                        <td className="p-4 text-sm font-semibold text-foreground">
                                                            {booking.student_name || booking.student_id}
                                                        </td>
                                                        <td className="p-4 whitespace-nowrap text-sm text-foreground/70">{fmtDateTime(booking.slot_start)}</td>
                                                        <td className="p-4 whitespace-nowrap text-sm text-foreground/70">{fmtDateTime(booking.slot_end)}</td>
                                                        <td className="p-4"><BookingStatusPill status={booking.status} /></td>
                                                        <td className="p-4">
                                                            <div className="flex flex-wrap justify-end gap-2">
                                                                {actions.length === 0 ? (
                                                                    <span className="text-xs text-foreground/40">—</span>
                                                                ) : (
                                                                    actions.map((action) => (
                                                                        <Button
                                                                            key={action.value}
                                                                            size="sm"
                                                                            variant={action.value === "cancelled" ? "outline" : "default"}
                                                                            loading={updatingBookingId === booking.id}
                                                                            disabled={!!updatingBookingId}
                                                                            onClick={() => changeBookingStatus(booking, action.value)}
                                                                        >
                                                                            {action.value === "completed" ? (
                                                                                <CheckCircle2 className="h-3.5 w-3.5" />
                                                                            ) : (
                                                                                <PenLine className="h-3.5 w-3.5" />
                                                                            )}
                                                                            {action.label}
                                                                        </Button>
                                                                    ))
                                                                )}
                                                            </div>
                                                        </td>
                                                    </tr>
                                                );
                                            })}
                                        </tbody>
                                    </table>
                                </div>
                            )}
                        </section>

                        <section className="card-surface overflow-hidden">
                            <div className="border-b border-border p-4">
                                <h2 className="h2-section">Lịch rảnh của tôi</h2>
                                <p className="text-xs text-foreground/55">
                                    Khung giờ rảnh dùng để học sinh đặt lịch mentoring.
                                </p>
                            </div>

                            <div className="grid gap-6 p-4 lg:grid-cols-[1fr_320px]">
                                <div>
                                    {availabilities.length === 0 ? (
                                        <div className="flex flex-col items-center justify-center rounded-xl border border-dashed border-border px-4 py-10 text-center">
                                            <Clock className="mb-2 h-7 w-7 text-foreground/30" />
                                            <p className="text-sm font-semibold text-foreground/70">Chưa có khung giờ rảnh</p>
                                            <p className="mt-1 text-xs text-foreground/50">
                                                Thêm khung giờ ở cột bên để học sinh biết khi nào bạn sẵn sàng.
                                            </p>
                                        </div>
                                    ) : (
                                        <ul className="space-y-2">
                                            {availabilities.map((slot) => (
                                                <li
                                                    key={slot.id}
                                                    className="flex items-center justify-between gap-3 rounded-lg border border-border bg-background/60 px-3 py-2"
                                                >
                                                    <span className="flex items-center gap-2 text-sm font-semibold text-foreground">
                                                        <CalendarDays className="h-4 w-4 text-muted-foreground" />
                                                        {DAY_LABELS[slot.day_of_week] ?? `Thứ ${slot.day_of_week}`}
                                                    </span>
                                                    <span className="font-mono text-sm text-foreground/70">
                                                        {slot.start_time} – {slot.end_time}
                                                    </span>
                                                </li>
                                            ))}
                                        </ul>
                                    )}
                                </div>

                                <div className="space-y-3 rounded-xl border border-border bg-background/40 p-4">
                                    <h3 className="flex items-center gap-2 text-sm font-bold text-foreground">
                                        <CalendarPlus className="h-4 w-4 text-muted-foreground" /> Thêm khung giờ
                                    </h3>
                                    <div>
                                        <label htmlFor="av-day" className="mb-1 block text-xs font-medium">Ngày trong tuần</label>
                                        <select
                                            id="av-day"
                                            className="form-select"
                                            value={availabilityForm.day_of_week}
                                            onChange={(e) => setAvailabilityForm({ ...availabilityForm, day_of_week: e.target.value })}
                                        >
                                            {DAY_LABELS.map((label, index) => (
                                                <option key={label} value={String(index)}>{label}</option>
                                            ))}
                                        </select>
                                    </div>
                                    <div className="grid grid-cols-2 gap-2">
                                        <div>
                                            <label htmlFor="av-start" className="mb-1 block text-xs font-medium">Bắt đầu</label>
                                            <input
                                                id="av-start"
                                                type="time"
                                                className="form-input"
                                                value={availabilityForm.start_time}
                                                onChange={(e) => setAvailabilityForm({ ...availabilityForm, start_time: e.target.value })}
                                            />
                                        </div>
                                        <div>
                                            <label htmlFor="av-end" className="mb-1 block text-xs font-medium">Kết thúc</label>
                                            <input
                                                id="av-end"
                                                type="time"
                                                className="form-input"
                                                value={availabilityForm.end_time}
                                                onChange={(e) => setAvailabilityForm({ ...availabilityForm, end_time: e.target.value })}
                                            />
                                        </div>
                                    </div>
                                    {availabilityError && <p className="text-xs text-destructive">{availabilityError}</p>}
                                    <Button
                                        className="w-full"
                                        size="sm"
                                        onClick={submitAvailability}
                                        loading={submittingAvailability}
                                        loadingText="Đang thêm…"
                                    >
                                        <Plus className="h-4 w-4" /> Thêm khung giờ
                                    </Button>
                                </div>
                            </div>
                        </section>

                        {pastBookings.length > 0 && (
                            <section className="card-surface overflow-hidden">
                                <div className="border-b border-border p-4">
                                    <h2 className="h2-section">Lịch sử buổi hẹn</h2>
                                </div>
                                <div className="overflow-x-auto">
                                    <table className="w-full min-w-[760px] border-collapse text-left">
                                        <thead>
                                            <tr className="bg-muted/40">
                                                <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Học sinh</th>
                                                <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Thời gian</th>
                                                <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Trạng thái</th>
                                            </tr>
                                        </thead>
                                        <tbody className="divide-y divide-border">
                                            {pastBookings.map((booking) => (
                                                <tr key={booking.id} className="transition-colors hover:bg-muted/30">
                                                    <td className="p-4 text-sm text-foreground/70">
                                                        {booking.student_name || booking.student_id}
                                                    </td>
                                                    <td className="p-4 whitespace-nowrap text-sm text-foreground/70">
                                                        {fmtDateTime(booking.slot_start)}
                                                    </td>
                                                    <td className="p-4"><BookingStatusPill status={booking.status} /></td>
                                                </tr>
                                            ))}
                                        </tbody>
                                    </table>
                                </div>
                            </section>
                        )}
                    </div>
                )}
            </ContentShell>

            {materialModal && (
                <div className="fixed inset-0 z-modal flex items-center justify-center bg-background/80 p-4 backdrop-blur-sm">
                    <div className="max-h-[90dvh] w-full max-w-lg overflow-y-auto rounded-xl border border-border bg-card p-6">
                        <div className="mb-4 flex items-start justify-between gap-3">
                            <div>
                                <h3 className="text-lg font-bold">Đăng học liệu</h3>
                                <p className="text-xs text-foreground/55">Chỉ đăng tài liệu bạn có quyền chia sẻ.</p>
                            </div>
                            <button
                                type="button"
                                aria-label="Đóng"
                                onClick={() => setMaterialModal(false)}
                                className="rounded-lg p-1 hover:bg-muted"
                            >
                                <X className="h-5 w-5" />
                            </button>
                        </div>

                        <form
                            onSubmit={(e) => {
                                e.preventDefault();
                                submitMaterial();
                            }}
                            className="space-y-4"
                        >
                            <div>
                                <label htmlFor="mt-title" className="mb-1 block text-sm font-medium">Tên học liệu *</label>
                                <input
                                    id="mt-title"
                                    className="form-input"
                                    value={materialForm.title}
                                    onChange={(e) => setMaterialForm({ ...materialForm, title: e.target.value })}
                                    placeholder="Ví dụ: Đề cương ôn tập Toán 12"
                                />
                                {materialErrors.title && <p className="mt-1 text-xs text-destructive">{materialErrors.title}</p>}
                            </div>

                            <div className="grid gap-4 sm:grid-cols-2">
                                <div>
                                    <label htmlFor="mt-type" className="mb-1 block text-sm font-medium">Loại học liệu</label>
                                    <select
                                        id="mt-type"
                                        className="form-select"
                                        value={materialForm.type}
                                        onChange={(e) => setMaterialForm({ ...materialForm, type: e.target.value })}
                                    >
                                        {MATERIAL_TYPES.map((option) => (
                                            <option key={option.value} value={option.value}>{option.label}</option>
                                        ))}
                                    </select>
                                </div>
                                <div>
                                    <label htmlFor="mt-subject" className="mb-1 block text-sm font-medium">Môn học</label>
                                    <select
                                        id="mt-subject"
                                        className="form-select"
                                        value={materialForm.subject}
                                        onChange={(e) => setMaterialForm({ ...materialForm, subject: e.target.value })}
                                    >
                                        <option value="">-- Chọn môn --</option>
                                        {SUBJECTS.map((subject) => (
                                            <option key={subject} value={subject}>{subject}</option>
                                        ))}
                                    </select>
                                </div>
                            </div>

                            <div>
                                <label htmlFor="mt-grade" className="mb-1 block text-sm font-medium">Khối / Lớp</label>
                                <input
                                    id="mt-grade"
                                    className="form-input"
                                    value={materialForm.grade}
                                    onChange={(e) => setMaterialForm({ ...materialForm, grade: e.target.value })}
                                    placeholder="Ví dụ: Lớp 12"
                                />
                            </div>

                            <div>
                                <label htmlFor="mt-url" className="mb-1 block text-sm font-medium">Đường dẫn tài liệu</label>
                                <input
                                    id="mt-url"
                                    type="url"
                                    className="form-input"
                                    value={materialForm.file_url}
                                    onChange={(e) => setMaterialForm({ ...materialForm, file_url: e.target.value })}
                                    placeholder="https://..."
                                />
                                {materialErrors.file_url && <p className="mt-1 text-xs text-destructive">{materialErrors.file_url}</p>}
                            </div>

                            <div>
                                <label htmlFor="mt-desc" className="mb-1 block text-sm font-medium">Mô tả</label>
                                <textarea
                                    id="mt-desc"
                                    rows={4}
                                    className="form-textarea"
                                    value={materialForm.description}
                                    onChange={(e) => setMaterialForm({ ...materialForm, description: e.target.value })}
                                    placeholder="Nội dung tóm tắt, đối tượng phù hợp…"
                                />
                            </div>

                            <div className="mt-6 flex gap-3">
                                <button
                                    type="button"
                                    onClick={() => setMaterialModal(false)}
                                    className="flex-1 rounded-lg border border-border bg-background px-4 py-2 text-sm font-medium hover:bg-muted"
                                >
                                    Hủy
                                </button>
                                <Button type="submit" className="flex-1" loading={submittingMaterial} loadingText="Đang đăng…">
                                    Đăng học liệu
                                </Button>
                            </div>
                        </form>
                    </div>
                </div>
            )}
        </div>
    );
}

export default function TeacherConsolePage() {
    return (
        <Suspense fallback={<div className="flex min-h-[60vh] items-center justify-center"><Loader2 className="h-8 w-8 animate-spin text-muted-foreground" /></div>}>
            <TeacherConsolePageInner />
        </Suspense>
    );
}
