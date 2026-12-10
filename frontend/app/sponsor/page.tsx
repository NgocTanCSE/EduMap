"use client";

import { useEscapeKey } from "@/src/hooks/useEscapeKey";
import { Suspense, useCallback, useEffect, useMemo, useState } from "react";
import Link from "next/link";
import { useSearchParams } from "next/navigation";
import {
    AlertCircle,
    Clock,
    ExternalLink,
    HandHeart,
    Loader2,
    MapPin,
    Plus,
    RefreshCw,
    Target,
    Trash2,
    TrendingUp,
    Users,
    Wallet,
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
import {
    impactMatchService,
    type SponsorNeed,
    type SponsorProfile,
} from "@/src/services/impact-match.service";
import { donateService, type DonationCampaign } from "@/src/services/donate.service";

type Tab = "needs" | "matches" | "campaigns";

type RankedMatch = {
    need_id: string;
    sponsor_id: string;
    match_score: number;
    match_reasons?: string[];
    next_steps?: string[];
    pre_filter_score?: number;
    need?: { id: string; title?: string; category?: string; location?: string; cost_estimate?: number };
    sponsor?: { id: string; name?: string; location?: string; budget_amount?: number };
};

type NeedForm = {
    title: string;
    description: string;
    category: string;
    urgency: string;
    cost_estimate: string;
    location: string;
    tags: string;
    apply_url: string;
};

const ALLOWED_ROLES = ["sponsor", "school", "school_rep", "university_rep", "business_partner", "moderator", "admin", "super_admin"];

const NEED_CATEGORIES = [
    { value: "education_equipment", label: "Thiết bị giáo dục" },
    { value: "scholarship", label: "Học bổng" },
    { value: "infrastructure", label: "Cơ sở hạ tầng" },
    { value: "environment", label: "Môi trường" },
    { value: "social_welfare", label: "An sinh xã hội" },
];

const URGENCY_OPTIONS = [
    { value: "critical", label: "Khẩn cấp" },
    { value: "high", label: "Cao" },
    { value: "medium", label: "Trung bình" },
    { value: "low", label: "Thấp" },
];

const URGENCY_LABELS: Record<string, string> = Object.fromEntries(
    URGENCY_OPTIONS.map((option) => [option.value, option.label]),
);

const CATEGORY_LABELS: Record<string, string> = Object.fromEntries(
    NEED_CATEGORIES.map((option) => [option.value, option.label]),
);

const NEED_STATUS_OPTIONS = [
    { value: "open", label: "Đang tìm nhà tài trợ" },
    { value: "matched", label: "Đã ghép — đang đàm phán" },
    { value: "funded", label: "Đã được tài trợ" },
    { value: "closed", label: "Đã đóng" },
];

const NEED_STATUS_LABELS: Record<string, string> = Object.fromEntries(
    NEED_STATUS_OPTIONS.map((option) => [option.value, option.label]),
);

const NEED_STATUS_TONES: Record<string, string> = {
    open: "bg-info/15 text-info border-info/30",
    matched: "bg-warning/15 text-warning border-warning/30",
    funded: "bg-success/15 text-success border-success/30",
    closed: "bg-muted/60 text-muted-foreground border-border",
};

type CampaignForm = {
    title: string;
    description: string;
    target_amount: string;
    start_date: string;
    end_date: string;
};

const EMPTY_CAMPAIGN_FORM: CampaignForm = {
    title: "",
    description: "",
    target_amount: "",
    start_date: "",
    end_date: "",
};

const EMPTY_NEED_FORM: NeedForm = {
    title: "",
    description: "",
    category: "education_equipment",
    urgency: "medium",
    cost_estimate: "",
    location: "",
    tags: "",
    apply_url: "",
};

function fmtMoney(value?: number | null): string {
    if (value === null || value === undefined || Number.isNaN(Number(value))) return "—";
    return `${Number(value).toLocaleString("vi-VN")} đ`;
}

function fmtDate(value?: string | null): string {
    if (!value) return "—";
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return String(value);
    return date.toLocaleDateString("vi-VN", {
        day: "2-digit",
        month: "2-digit",
        year: "numeric",
    });
}

function matchTone(score: number): string {    if (score >= 75) return "bg-success/10 text-success border-success/30";
    if (score >= 50) return "bg-secondary text-foreground/70 border-border";
    return "bg-muted/50 text-foreground/60 border-border";
}

function SponsorConsolePageInner() {
    const { user, loading: authLoading } = useAuth();
    const role = String(user?.role ?? "");
    const canManage = !!role && ALLOWED_ROLES.includes(role);
    const searchParams = useSearchParams();

    const [tab, setTab] = useState<Tab>(() => {
        const requested = searchParams.get("tab");
        return requested === "matches" || requested === "campaigns" ? requested : "needs";
    });

    useEffect(() => {
        const requested = searchParams.get("tab");
        if (requested === "needs" || requested === "matches" || requested === "campaigns") {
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

    const [needs, setNeeds] = useState<SponsorNeed[]>([]);
    const [sponsors, setSponsors] = useState<SponsorProfile[]>([]);
    const [campaigns, setCampaigns] = useState<DonationCampaign[]>([]);
    const [rankedMatches, setRankedMatches] = useState<RankedMatch[]>([]);
    const [matchesWarming, setMatchesWarming] = useState(false);
    const [matchesDegraded, setMatchesDegraded] = useState(false);
    const [loading, setLoading] = useState(true);
    const [loadingMatches, setLoadingMatches] = useState(false);
    const [loadError, setLoadError] = useState<string | null>(null);

    const [campaignModal, setCampaignModal] = useState(false);
    const [campaignForm, setCampaignForm] = useState<CampaignForm>(EMPTY_CAMPAIGN_FORM);
    const [campaignErrors, setCampaignErrors] = useState<Record<string, string>>({});
    const [campaignSubmitting, setCampaignSubmitting] = useState(false);
    const [needModal, setNeedModal] = useState(false);

    useEscapeKey(campaignModal, () => setCampaignModal(false));
    useEscapeKey(needModal, () => setNeedModal(false));
    const [needForm, setNeedForm] = useState<NeedForm>(EMPTY_NEED_FORM);
    const [needErrors, setNeedErrors] = useState<Record<string, string>>({});
    const [submitting, setSubmitting] = useState(false);
    const [updatingNeedId, setUpdatingNeedId] = useState<string | null>(null);

    const deleteNeed = async (need: SponsorNeed) => {
        if (!window.confirm(`Xoá vĩnh viễn nhu cầu "${need.title}"?`)) return;
        setUpdatingNeedId(need.id);
        try {
            await impactMatchService.deleteNeed(need.id);
            toast.success("Đã xoá nhu cầu.");
            await loadNeeds();
        } catch (error: any) {
            toast.error(error?.message || "Không xoá được nhu cầu.");
        } finally {
            setUpdatingNeedId(null);
        }
    };

    const changeNeedStatus = async (need: SponsorNeed, status: string) => {
        if (status === String(need.status || "open").toLowerCase()) return;
        if (status === "closed" && !window.confirm(`Đóng hồ sơ nhu cầu "${need.title}"? Nhu cầu sẽ ẩn khỏi danh sách đang mở và kết quả ghép nối AI.`)) return;
        setUpdatingNeedId(need.id);
        try {
            await impactMatchService.updateNeedStatus(need.id, status as any);
            toast.success(`Đã chuyển trạng thái: ${NEED_STATUS_LABELS[status] || status}`);
            await loadNeeds();
        } catch (error: any) {
            toast.error(error?.message || "Không đổi được trạng thái nhu cầu.");
        } finally {
            setUpdatingNeedId(null);
        }
    };

    const loadNeeds = useCallback(async () => {
        try {
            const data = await impactMatchService.getNeeds({ limit: 50 });
            setNeeds(Array.isArray(data?.items) ? data.items : []);
        } catch (error: any) {
            setLoadError(error?.message || "Không tải được danh sách nhu cầu.");
            setNeeds([]);
        }
    }, []);

    const loadSponsors = useCallback(async () => {
        try {
            const data = await impactMatchService.getSponsors({ limit: 50 });
            setSponsors(Array.isArray(data?.items) ? data.items : []);
        } catch {
            setSponsors([]);
        }
    }, []);

    const loadCampaigns = useCallback(async () => {
        try {
            const list = await donateService.getAllCampaigns();
            setCampaigns(Array.isArray(list) ? list : []);
        } catch {
            setCampaigns([]);
        }
    }, []);

    const loadMatches = useCallback(async (refresh = false) => {
        setLoadingMatches(true);
        try {
            const data: any = await impactMatchService.getCachedRankings(refresh);
            const items = data?.ranked_matches ?? [];
            setRankedMatches(Array.isArray(items) ? items : []);
            setMatchesWarming(!data?.ranked_matches && !!data?.status);
            setMatchesDegraded(!!data?.degraded);
            if (data?.degraded && data?.reason) {
                toast.info("Kết quả ghép nối đang dùng phương án dự phòng.");
            }
        } catch (error: any) {
            setRankedMatches([]);
            setMatchesWarming(false);
            setMatchesDegraded(false);
            toast.error(error?.message || "Không tải được kết quả ghép nối.");
        } finally {
            setLoadingMatches(false);
        }
    }, []);

    const loadAll = useCallback(async () => {
        if (!canManage) return;
        setLoading(true);
        setLoadError(null);
        try {
            await Promise.all([loadNeeds(), loadSponsors(), loadCampaigns()]);
        } finally {
            setLoading(false);
        }
    }, [canManage, loadNeeds, loadSponsors, loadCampaigns]);

    useEffect(() => {
        loadAll();
    }, [loadAll]);

    useEffect(() => {
        if (canManage && tab === "matches") {
            loadMatches(false);
        }
    }, [canManage, tab, loadMatches]);

    const needById = useMemo(() => {
        const map = new Map<string, SponsorNeed>();
        needs.forEach((need) => map.set(String(need.id), need));
        return map;
    }, [needs]);

    const sponsorById = useMemo(() => {
        const map = new Map<string, SponsorProfile>();
        sponsors.forEach((sponsor) => map.set(String(sponsor.id), sponsor));
        return map;
    }, [sponsors]);

    const openNeedModal = () => {
        setNeedErrors({});
        setNeedForm(EMPTY_NEED_FORM);
        setNeedModal(true);
    };

    const openCampaignModal = () => {
        setCampaignErrors({});
        setCampaignForm(EMPTY_CAMPAIGN_FORM);
        setCampaignModal(true);
    };

    const submitCampaign = async () => {
        const errors: Record<string, string> = {};
        if (!campaignForm.title.trim()) errors.title = "Vui lòng nhập tên chiến dịch.";
        if (!campaignForm.description.trim()) errors.description = "Vui lòng mô tả chiến dịch.";
        const target = Number(campaignForm.target_amount);
        if (!campaignForm.target_amount || !Number.isFinite(target) || target <= 0) {
            errors.target_amount = "Mục tiêu phải là số lớn hơn 0.";
        }
        setCampaignErrors(errors);
        if (Object.keys(errors).length > 0) return;

        setCampaignSubmitting(true);
        try {
            await donateService.createCampaign({
                title: campaignForm.title.trim(),
                description: campaignForm.description.trim(),
                target_amount: target,
                start_date: campaignForm.start_date || null,
                end_date: campaignForm.end_date || null,
            });
            toast.success("Đã tạo chiến dịch quyên góp.");
            setCampaignModal(false);
            setCampaignForm(EMPTY_CAMPAIGN_FORM);
            await loadCampaigns();
        } catch (error: any) {
            toast.error(error?.message || "Không tạo được chiến dịch.");
        } finally {
            setCampaignSubmitting(false);
        }
    };

    const submitNeed = async () => {
        const errors: Record<string, string> = {};
        if (!needForm.title.trim()) errors.title = "Vui lòng nhập tiêu đề nhu cầu.";
        if (!needForm.description.trim()) errors.description = "Vui lòng mô tả nhu cầu.";
        if (!needForm.category) errors.category = "Vui lòng chọn danh mục.";
        if (needForm.cost_estimate && !Number.isFinite(Number(needForm.cost_estimate))) {
            errors.cost_estimate = "Chi phí phải là một con số.";
        }
        if (needForm.apply_url && !/^https?:\/\//i.test(needForm.apply_url.trim())) {
            errors.apply_url = "Đường dẫn phải bắt đầu bằng http:// hoặc https://";
        }
        setNeedErrors(errors);
        if (Object.keys(errors).length > 0) return;

        const payload = {
            title: needForm.title.trim(),
            description: needForm.description.trim() || undefined,
            category: needForm.category,
            urgency: needForm.urgency,
            cost_estimate: needForm.cost_estimate ? Number(needForm.cost_estimate) : 0,
            location: needForm.location.trim() || undefined,
            tags: needForm.tags
                ? needForm.tags.split(",").map((tag) => tag.trim()).filter(Boolean)
                : [],
            apply_url: needForm.apply_url.trim() || undefined,
        };

        setSubmitting(true);
        try {
            await impactMatchService.createNeed(payload as any);
            toast.success("Đã đăng nhu cầu tài trợ.");
            setNeedModal(false);
            await loadNeeds();
        } catch (error: any) {
            toast.error(error?.message || "Không đăng được nhu cầu.");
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
        return (
            <ContentShell>
                <div className="card-surface mx-auto max-w-xl space-y-4 p-6 text-center">
                    <div className="mx-auto flex h-12 w-12 items-center justify-center rounded-xl border border-border bg-secondary text-foreground/70">
                        <HandHeart className="h-6 w-6" />
                    </div>
                    <h1 className="h2-section">Bạn không có quyền truy cập trang này.</h1>
                    <p className="text-sm text-foreground/55">
                        Bảng điều khiển Tài trợ dành cho nhà tài trợ, tổ chức hoặc quản trị viên.
                        {!user ? " Bạn cần đăng nhập trước." : ""}
                    </p>
                    <div className="flex flex-wrap items-center justify-center gap-2">
                        <Button onClick={() => (window.location.href = "/auth/login?redirect=/sponsor")}>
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

    return (
        <div className="flex min-h-dvh flex-col">
            <HubTabBar hubId="contribute" />
            <ContentShell>
                <SectionHeader
                    title="Bảng điều khiển Tài trợ"
                    subtitle="Đăng nhu cầu cần tài trợ, theo dõi kết quả ghép nối AI và các chiến dịch gây quỹ đang mở."
                    icon={HandHeart}
                    right={
                        <div className="flex flex-wrap items-center gap-2">
                            <Link href="/impact-match" className="form-button px-3">
                                <ExternalLink className="h-4 w-4" /> ImpactMatch
                            </Link>
                            <Button variant="outline" size="sm" onClick={loadAll} loading={loading}>
                                <RefreshCw className="h-4 w-4" /> Làm mới
                            </Button>
                        </div>
                    }
                />

                <RoleConsoleStrip
                    icon={HandHeart}
                    tone="success"
                    roleLabel="Nhà tài trợ"
                    summary="Bạn đang ghép nhu cầu với nguồn lực và theo dõi tác động xã hội."
                    chips={[
                        { label: "nhu cầu", value: String(needs.length) },
                        { label: "chiến dịch", value: String(campaigns.length) },
                    ]}
                />

                <div className="flex flex-wrap items-center gap-2">
                    <button
                        type="button"
                        aria-pressed={tab === "needs"}
                        onClick={() => selectTab("needs")}
                        className={`inline-flex items-center gap-2 rounded-lg border px-3 py-2 text-sm font-semibold transition-colors ${tab === "needs"
                                ? "border-primary bg-primary text-primary-foreground"
                                : "border-border bg-card text-foreground/70 hover:bg-muted/50"
                            }`}
                    >
                        <Target className="h-4 w-4" /> Nhu cầu
                        <span className="rounded-md bg-background/20 px-1.5 py-0.5 text-[10px] font-bold">
                            {needs.length}
                        </span>
                    </button>
                    <button
                        type="button"
                        aria-pressed={tab === "matches"}
                        onClick={() => selectTab("matches")}
                        className={`inline-flex items-center gap-2 rounded-lg border px-3 py-2 text-sm font-semibold transition-colors ${tab === "matches"
                                ? "border-primary bg-primary text-primary-foreground"
                                : "border-border bg-card text-foreground/70 hover:bg-muted/50"
                            }`}
                    >
                        <TrendingUp className="h-4 w-4" /> Ghép nối
                        <span className="rounded-md bg-background/20 px-1.5 py-0.5 text-[10px] font-bold">
                            {rankedMatches.length}
                        </span>
                    </button>
                    <button
                        type="button"
                        aria-pressed={tab === "campaigns"}
                        onClick={() => selectTab("campaigns")}
                        className={`inline-flex items-center gap-2 rounded-lg border px-3 py-2 text-sm font-semibold transition-colors ${tab === "campaigns"
                                ? "border-primary bg-primary text-primary-foreground"
                                : "border-border bg-card text-foreground/70 hover:bg-muted/50"
                            }`}
                    >
                        <Wallet className="h-4 w-4" /> Chiến dịch
                        <span className="rounded-md bg-background/20 px-1.5 py-0.5 text-[10px] font-bold">
                            {campaigns.length}
                        </span>
                    </button>
                </div>

                {loadError && (
                    <div className="flex items-start gap-2 rounded-lg border border-destructive/30 bg-destructive/10 p-3 text-sm text-destructive">
                        <AlertCircle className="mt-0.5 h-4 w-4 shrink-0" />
                        <span>{loadError}</span>
                    </div>
                )}

                {tab === "needs" && (
                    <section className="card-surface overflow-hidden">
                        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-border p-4">
                            <div>
                                <h2 className="h2-section">Nhu cầu cần tài trợ</h2>
                                <p className="text-xs text-foreground/55">
                                    Nhu cầu đã đóng sẽ không hiện trong danh sách ghép nối AI.
                                </p>
                            </div>
                            <div className="flex flex-wrap items-center gap-2">
                                <Link href="/map" className="form-button px-3">
                                    <MapPin className="h-4 w-4" /> Xem trên bản đồ
                                </Link>
                                <Button size="sm" onClick={openNeedModal}>
                                    <Plus className="h-4 w-4" /> Đăng nhu cầu
                                </Button>
                            </div>
                        </div>

                        {loading ? (
                            <div className="flex items-center gap-2 p-6 text-sm text-muted-foreground">
                                <Loader2 className="h-4 w-4 animate-spin" /> Đang tải nhu cầu…
                            </div>
                        ) : needs.length === 0 ? (
                            <EmptyState
                                icon={<Target className="h-7 w-7 text-foreground/30" />}
                                title="Chưa có nhu cầu nào"
                                description="Đăng nhu cầu đầu tiên để AI bắt đầu ghép nối với nhà tài trợ phù hợp."
                                action={{ label: "Đăng nhu cầu", onClick: openNeedModal }}
                            />
                        ) : (
                            <div className="overflow-x-auto">
                                <table className="w-full min-w-[900px] border-collapse text-left">
                                    <thead>
                                        <tr className="bg-muted/40">
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Nhu cầu</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Danh mục</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Chi phí dự kiến</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Khu vực</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Độ khẩn</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Trạng thái</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Ngày</th>
                                        </tr>
                                    </thead>
                                    <tbody className="divide-y divide-border">
                                        {needs.map((need) => {
                                            const urgency = String(need.urgency || "medium").toLowerCase();
                                            const tone =
                                                urgency === "critical"
                                                    ? "bg-destructive/10 text-destructive border-destructive/30"
                                                    : urgency === "high"
                                                        ? "bg-warning/15 text-warning border-warning/30"
                                                        : "bg-muted/50 text-foreground/60 border-border";
                                            return (
                                                <tr key={need.id} className="transition-colors hover:bg-muted/30">
                                                    <td className="p-4">
                                                        <p className="line-clamp-1 text-sm font-semibold text-foreground">{need.title}</p>
                                                        {need.description && (
                                                            <p className="line-clamp-1 text-[11px] text-foreground/50">{need.description}</p>
                                                        )}
                                                    </td>
                                                    <td className="p-4 text-sm text-foreground/70">
                                                        {CATEGORY_LABELS[String(need.category)] || need.category || "—"}
                                                    </td>
                                                    <td className="p-4 whitespace-nowrap text-sm text-foreground/70">
                                                        {fmtMoney(need.cost_estimate)}
                                                    </td>
                                                    <td className="p-4 text-sm text-foreground/70">
                                                        <span className="line-clamp-1">{need.location || "Toàn quốc"}</span>
                                                    </td>
                                                    <td className="p-4">
                                                        <span className={`inline-flex whitespace-nowrap rounded-md border px-2 py-1 text-[10px] font-bold uppercase tracking-wider ${tone}`}>
                                                            {URGENCY_LABELS[urgency] || need.urgency || "—"}
                                                        </span>
                                                    </td>
                                                    <td className="p-4">
                                                        <div className="flex items-center gap-1.5">
                                                            <select
                                                                value={String(need.status || "open").toLowerCase()}
                                                                disabled={updatingNeedId === need.id}
                                                                onChange={(e) => void changeNeedStatus(need, e.target.value)}
                                                                aria-label={`Đổi trạng thái nhu cầu ${need.title}`}
                                                                className={`h-9 min-w-[10rem] rounded-lg border px-2 text-[11px] font-bold outline-none focus:border-primary disabled:opacity-50 ${NEED_STATUS_TONES[String(need.status || "open").toLowerCase()] || NEED_STATUS_TONES.open}`}
                                                            >
                                                                {NEED_STATUS_OPTIONS.map((option) => (
                                                                    <option key={option.value} value={option.value}>{option.label}</option>
                                                                ))}
                                                            </select>
                                                            <button
                                                                type="button"
                                                                disabled={updatingNeedId === need.id}
                                                                onClick={() => void deleteNeed(need)}
                                                                aria-label={`Xoá nhu cầu ${need.title}`}
                                                                title="Xoá nhu cầu"
                                                                className="rounded-lg border border-border p-2 text-destructive transition-colors hover:bg-destructive/10 disabled:opacity-50"
                                                            >
                                                                <Trash2 className="h-3.5 w-3.5" />
                                                            </button>
                                                        </div>
                                                    </td>
                                                    <td className="p-4 whitespace-nowrap text-sm text-foreground/70">{fmtDate(need.created_at)}</td>
                                                </tr>
                                            );
                                        })}
                                    </tbody>
                                </table>
                            </div>
                        )}
                    </section>
                )}

                {tab === "matches" && (
                    <section className="card-surface overflow-hidden">
                        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-border p-4">
                            <div>
                                <h2 className="h2-section">Kết quả ghép nối AI</h2>
                                <p className="text-xs text-foreground/55">
                                    Bảng xếp hạng do bộ lập lịch tự động tính; bấm “Tính lại” để yêu cầu bản mới.
                                </p>
                            </div>
                            <Button
                                variant="outline"
                                size="sm"
                                onClick={() => loadMatches(true)}
                                loading={loadingMatches}
                                loadingText="Đang tính…"
                            >
                                <RefreshCw className="h-4 w-4" /> Tính lại
                            </Button>
                        </div>

                        {matchesDegraded && (
                            <div className="flex items-start gap-2 border-b border-border bg-muted/40 px-4 py-2 text-xs text-foreground/60">
                                <AlertCircle className="mt-0.5 h-3.5 w-3.5 shrink-0 text-warning" />
                                Kết quả dùng phương án dự phòng vì AI chưa sẵn sàng.
                            </div>
                        )}

                        {loadingMatches ? (
                            <div className="flex items-center gap-2 p-6 text-sm text-muted-foreground">
                                <Loader2 className="h-4 w-4 animate-spin" /> Đang tải kết quả ghép nối…
                            </div>
                        ) : rankedMatches.length === 0 ? (
                            <EmptyState
                                icon={<TrendingUp className="h-7 w-7 text-foreground/30" />}
                                title={
                                    matchesWarming
                                        ? "AI đang tính kết quả ghép nối"
                                        : "Chưa có kết quả ghép nối (đang chờ AI)"
                                }
                                description={
                                    matchesWarming
                                        ? "Bộ lập lịch vừa được kích hoạt. Kết quả sẽ hiện ở đây sau ít phút — bấm “Tính lại” để thử ngay."
                                        : "Bộ lập lịch tính ghép nối định kỳ. Khi có đủ nhu cầu và nhà tài trợ, kết quả sẽ hiện ở đây."
                                }
                            />
                        ) : (
                            <div className="overflow-x-auto">
                                <table className="w-full min-w-[900px] border-collapse text-left">
                                    <thead>
                                        <tr className="bg-muted/40">
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Nhu cầu</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Nhà tài trợ</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Điểm ghép</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Lý do</th>
                                        </tr>
                                    </thead>
                                    <tbody className="divide-y divide-border">
                                        {rankedMatches.map((match) => {
                                            const needTitle =
                                                match.need?.title ||
                                                needById.get(String(match.need_id))?.title ||
                                                "Nhu cầu không xác định";
                                            const sponsorName =
                                                match.sponsor?.name ||
                                                sponsorById.get(String(match.sponsor_id))?.name ||
                                                "Nhà tài trợ không xác định";
                                            const score = Number(match.match_score) || 0;
                                            const reasons = match.match_reasons ?? [];
                                            return (
                                                <tr key={`${match.need_id}-${match.sponsor_id}`} className="transition-colors hover:bg-muted/30">
                                                    <td className="p-4">
                                                        <p className="line-clamp-1 text-sm font-semibold text-foreground">{needTitle}</p>
                                                        {match.need?.location && (
                                                            <p className="line-clamp-1 text-[11px] text-foreground/50">{match.need.location}</p>
                                                        )}
                                                    </td>
                                                    <td className="p-4">
                                                        <p className="line-clamp-1 text-sm text-foreground/70">{sponsorName}</p>
                                                        {match.sponsor?.budget_amount !== undefined && (
                                                            <p className="text-[11px] text-foreground/50">
                                                                Ngân sách {fmtMoney(match.sponsor.budget_amount)}
                                                            </p>
                                                        )}
                                                    </td>
                                                    <td className="p-4">
                                                        <span className={`inline-flex min-w-[3.25rem] justify-center rounded-md border px-2 py-1 font-mono text-xs font-bold ${matchTone(score)}`}>
                                                            {score.toFixed(1)}
                                                        </span>
                                                    </td>
                                                    <td className="p-4">
                                                        {reasons.length === 0 ? (
                                                            <span className="text-xs text-foreground/40">—</span>
                                                        ) : (
                                                            <ul className="list-disc space-y-0.5 pl-4 text-xs text-foreground/65">
                                                                {reasons.slice(0, 3).map((reason, index) => (
                                                                    <li key={`${match.need_id}-${match.sponsor_id}-r${index}`} className="line-clamp-2">
                                                                        {reason}
                                                                    </li>
                                                                ))}
                                                            </ul>
                                                        )}
                                                    </td>
                                                </tr>
                                            );
                                        })}
                                    </tbody>
                                </table>
                            </div>
                        )}
                    </section>
                )}

                {tab === "campaigns" && (
                    <section className="card-surface overflow-hidden">
                        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-border p-4">
                            <div>
                                <h2 className="h2-section">Chiến dịch gây quỹ đang mở</h2>
                                <p className="text-xs text-foreground/55">
                                    Đăng chiến dịch mới hoặc mở trang ủng hộ để theo dõi tiến độ.
                                </p>
                            </div>
                            <div className="flex flex-wrap items-center gap-2">
                                <Button onClick={openCampaignModal}>
                                    <Plus className="h-4 w-4" /> Tạo chiến dịch
                                </Button>
                                <Link href="/map?tool=donate" className="form-button px-3">
                                    <Wallet className="h-4 w-4" /> Mở trang ủng hộ
                                </Link>
                            </div>
                        </div>

                        {loading ? (
                            <div className="flex items-center gap-2 p-6 text-sm text-muted-foreground">
                                <Loader2 className="h-4 w-4 animate-spin" /> Đang tải chiến dịch…
                            </div>
                        ) : campaigns.length === 0 ? (
                            <EmptyState
                                icon={<Wallet className="h-7 w-7 text-foreground/30" />}
                                title="Chưa có chiến dịch nào"
                                description="Chiến dịch gây quỹ chưa được mở hoặc chưa được nhà trường đăng tải."
                            />
                        ) : (
                            <div className="overflow-x-auto">
                                <table className="w-full min-w-[880px] border-collapse text-left">
                                    <thead>
                                        <tr className="bg-muted/40">
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Chiến dịch</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Tiến độ</th>
                                            <th className="p-4 text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Kết thúc</th>
                                            <th className="p-4 text-right text-[11px] font-bold uppercase tracking-wider text-muted-foreground/70">Thao tác</th>
                                        </tr>
                                    </thead>
                                    <tbody className="divide-y divide-border">
                                        {campaigns.map((campaign) => {
                                            const target = Number(campaign.target_amount) || 0;
                                            const current = Number(campaign.current_amount) || 0;
                                            const pct = target > 0 ? Math.min(100, Math.round((current / target) * 100)) : 0;
                                            return (
                                                <tr key={campaign.id} className="transition-colors hover:bg-muted/30">
                                                    <td className="p-4">
                                                        <p className="line-clamp-1 text-sm font-semibold text-foreground">{campaign.title}</p>
                                                        {campaign.address && (
                                                            <p className="line-clamp-1 text-[11px] text-foreground/50">{campaign.address}</p>
                                                        )}
                                                    </td>
                                                    <td className="p-4">
                                                        <div className="min-w-[10rem] space-y-1">
                                                            {target > 0 ? (
                                                                <>
                                                                    <div className="h-2 w-full overflow-hidden rounded-full bg-muted">
                                                                        <div
                                                                            className="h-full rounded-full bg-primary"
                                                                            style={{ width: `${pct}%` }}
                                                                        />
                                                                    </div>
                                                                    <p className="text-[11px] text-foreground/60">
                                                                        {fmtMoney(current)} / {fmtMoney(target)} · {pct}%
                                                                    </p>
                                                                </>
                                                            ) : (
                                                                <p className="text-[11px] text-foreground/60">
                                                                    Chưa đặt mục tiêu · Đã nhận {fmtMoney(current)}
                                                                </p>
                                                            )}
                                                        </div>
                                                    </td>
                                                    <td className="p-4 whitespace-nowrap text-sm text-foreground/70">
                                                        {fmtDate(campaign.end_date)}
                                                    </td>
                                                    <td className="p-4 text-right">
                                                        <Link
                                                            href="/map?tool=donate"
                                                            className="inline-flex items-center gap-1 text-sm font-semibold text-foreground/70 hover:text-foreground hover:underline"
                                                        >
                                                            Ủng hộ <ExternalLink className="h-3.5 w-3.5" />
                                                        </Link>
                                                    </td>
                                                </tr>
                                            );
                                        })}
                                    </tbody>
                                </table>
                            </div>
                        )}
                    </section>
                )}

                {tab === "matches" && sponsors.length > 0 && (
                    <section className="card-surface p-4">
                        <h2 className="flex items-center gap-2 text-sm font-bold text-foreground">
                            <Users className="h-4 w-4 text-muted-foreground" /> Nhà tài trợ trong hệ thống
                        </h2>
                        <p className="mt-1 text-xs text-foreground/55">
                            AI chỉ ghép nhu cầu với những nhà tài trợ đang hoạt động có ngân sách đủ chi trả.
                        </p>
                        <div className="mt-3 flex flex-wrap gap-2">
                            {sponsors.slice(0, 12).map((sponsor) => (
                                <span
                                    key={sponsor.id}
                                    className="inline-flex items-center gap-1.5 rounded-lg border border-border bg-background/60 px-2.5 py-1.5 text-xs text-foreground/70"
                                >
                                    <Clock className="h-3 w-3 text-muted-foreground" />
                                    {sponsor.name}
                                </span>
                            ))}
                        </div>
                    </section>
                )}
            </ContentShell>

            {needModal && (
                <div className="fixed inset-0 z-modal flex items-center justify-center bg-background/80 p-4 backdrop-blur-sm">
                    <div className="max-h-[90dvh] w-full max-w-lg overflow-y-auto rounded-xl border border-border bg-card p-6">
                        <div className="mb-4 flex items-start justify-between gap-3">
                            <div>
                                <h3 className="text-lg font-bold">Đăng nhu cầu tài trợ</h3>
                                <p className="text-xs text-foreground/55">Mô tả càng rõ, AI ghép nối càng chính xác.</p>
                            </div>
                            <button
                                type="button"
                                aria-label="Đóng"
                                onClick={() => setNeedModal(false)}
                                className="rounded-lg p-1 hover:bg-muted"
                            >
                                <X className="h-5 w-5" />
                            </button>
                        </div>

                        <form
                            onSubmit={(e) => {
                                e.preventDefault();
                                submitNeed();
                            }}
                            className="space-y-4"
                        >
                            <div>
                                <label htmlFor="nd-title" className="mb-1 block text-sm font-medium">Tiêu đề *</label>
                                <input
                                    id="nd-title"
                                    className="form-input"
                                    value={needForm.title}
                                    onChange={(e) => setNeedForm({ ...needForm, title: e.target.value })}
                                    placeholder="Ví dụ: Xây thư viện STEM cho THPT Trấn Biên"
                                />
                                {needErrors.title && <p className="mt-1 text-xs text-destructive">{needErrors.title}</p>}
                            </div>

                            <div>
                                <label htmlFor="nd-desc" className="mb-1 block text-sm font-medium">Mô tả *</label>
                                <textarea
                                    id="nd-desc"
                                    rows={3}
                                    className="form-textarea"
                                    value={needForm.description}
                                    onChange={(e) => setNeedForm({ ...needForm, description: e.target.value })}
                                    placeholder="Mục tiêu, đối tượng hưởng lợi, kết quả mong đợi…"
                                />
                                {needErrors.description && <p className="mt-1 text-xs text-destructive">{needErrors.description}</p>}
                            </div>

                            <div className="grid gap-4 sm:grid-cols-2">
                                <div>
                                    <label htmlFor="nd-category" className="mb-1 block text-sm font-medium">Danh mục *</label>
                                    <select
                                        id="nd-category"
                                        className="form-select"
                                        value={needForm.category}
                                        onChange={(e) => setNeedForm({ ...needForm, category: e.target.value })}
                                    >
                                        {NEED_CATEGORIES.map((option) => (
                                            <option key={option.value} value={option.value}>{option.label}</option>
                                        ))}
                                    </select>
                                    {needErrors.category && <p className="mt-1 text-xs text-destructive">{needErrors.category}</p>}
                                </div>
                                <div>
                                    <label htmlFor="nd-urgency" className="mb-1 block text-sm font-medium">Độ khẩn cấp</label>
                                    <select
                                        id="nd-urgency"
                                        className="form-select"
                                        value={needForm.urgency}
                                        onChange={(e) => setNeedForm({ ...needForm, urgency: e.target.value })}
                                    >
                                        {URGENCY_OPTIONS.map((option) => (
                                            <option key={option.value} value={option.value}>{option.label}</option>
                                        ))}
                                    </select>
                                </div>
                            </div>

                            <div className="grid gap-4 sm:grid-cols-2">
                                <div>
                                    <label htmlFor="nd-cost" className="mb-1 block text-sm font-medium">Chi phí dự kiến (VND)</label>
                                    <input
                                        id="nd-cost"
                                        type="number"
                                        min={0}
                                        className="form-input"
                                        value={needForm.cost_estimate}
                                        onChange={(e) => setNeedForm({ ...needForm, cost_estimate: e.target.value })}
                                        placeholder="200000000"
                                    />
                                    {needErrors.cost_estimate && <p className="mt-1 text-xs text-destructive">{needErrors.cost_estimate}</p>}
                                </div>
                                <div>
                                    <label htmlFor="nd-location" className="mb-1 block text-sm font-medium">Khu vực</label>
                                    <input
                                        id="nd-location"
                                        className="form-input"
                                        value={needForm.location}
                                        onChange={(e) => setNeedForm({ ...needForm, location: e.target.value })}
                                        placeholder="Biên Hòa, Đồng Nai"
                                    />
                                </div>
                            </div>

                            <div>
                                <label htmlFor="nd-tags" className="mb-1 block text-sm font-medium">Thẻ — cách nhau bằng dấu phẩy</label>
                                <input
                                    id="nd-tags"
                                    className="form-input"
                                    value={needForm.tags}
                                    onChange={(e) => setNeedForm({ ...needForm, tags: e.target.value })}
                                    placeholder="stem, thư viện, thiết bị"
                                />
                            </div>

                            <div>
                                <label htmlFor="nd-url" className="mb-1 block text-sm font-medium">Nguồn chính thức</label>
                                <input
                                    id="nd-url"
                                    type="url"
                                    className="form-input"
                                    value={needForm.apply_url}
                                    onChange={(e) => setNeedForm({ ...needForm, apply_url: e.target.value })}
                                    placeholder="https://..."
                                />
                                {needErrors.apply_url && <p className="mt-1 text-xs text-destructive">{needErrors.apply_url}</p>}
                            </div>

                            <div className="mt-6 flex gap-3">
                                <button
                                    type="button"
                                    onClick={() => setNeedModal(false)}
                                    className="flex-1 rounded-lg border border-border bg-background px-4 py-2 text-sm font-medium hover:bg-muted"
                                >
                                    Hủy
                                </button>
                                <Button type="submit" className="flex-1" loading={submitting} loadingText="Đang đăng…">
                                    Đăng nhu cầu
                                </Button>
                            </div>
                        </form>
                    </div>
                </div>
            )}

            {campaignModal && (
                <div className="fixed inset-0 z-modal flex items-center justify-center bg-background/80 p-4 backdrop-blur-sm">
                    <div className="max-h-[90dvh] w-full max-w-lg overflow-y-auto rounded-xl border border-border bg-card p-6">
                        <div className="mb-4 flex items-start justify-between gap-3">
                            <div>
                                <h3 className="text-lg font-bold">Tạo chiến dịch quyên góp</h3>
                                <p className="text-xs text-foreground/55">Chiến dịch sẽ hiển thị trên bản đồ để người dùng ủng hộ.</p>
                            </div>
                            <button type="button" onClick={() => setCampaignModal(false)} aria-label="Đóng" className="form-button h-8 w-8 p-0">
                                <X className="h-4 w-4" />
                            </button>
                        </div>
                        <form
                            onSubmit={(e) => {
                                e.preventDefault();
                                submitCampaign();
                            }}
                            className="space-y-3"
                        >
                            <label className="block space-y-1.5">
                                <span className="label-form">Tên chiến dịch</span>
                                <input value={campaignForm.title} onChange={(e) => setCampaignForm({ ...campaignForm, title: e.target.value })} className="form-input" placeholder="Ví dụ: Trao 100 suất học bổng" />
                                {campaignErrors.title && <span className="text-[11px] text-destructive">{campaignErrors.title}</span>}
                            </label>
                            <label className="block space-y-1.5">
                                <span className="label-form">Mục tiêu (VNĐ)</span>
                                <input type="number" value={campaignForm.target_amount} onChange={(e) => setCampaignForm({ ...campaignForm, target_amount: e.target.value })} className="form-input" placeholder="50000000" />
                                {campaignErrors.target_amount && <span className="text-[11px] text-destructive">{campaignErrors.target_amount}</span>}
                            </label>
                            <div className="grid gap-3 sm:grid-cols-2">
                                <label className="block space-y-1.5">
                                    <span className="label-form">Bắt đầu</span>
                                    <input type="date" value={campaignForm.start_date} onChange={(e) => setCampaignForm({ ...campaignForm, start_date: e.target.value })} className="form-input" />
                                </label>
                                <label className="block space-y-1.5">
                                    <span className="label-form">Kết thúc</span>
                                    <input type="date" value={campaignForm.end_date} onChange={(e) => setCampaignForm({ ...campaignForm, end_date: e.target.value })} className="form-input" />
                                </label>
                            </div>
                            <label className="block space-y-1.5">
                                <span className="label-form">Mô tả</span>
                                <textarea rows={4} value={campaignForm.description} onChange={(e) => setCampaignForm({ ...campaignForm, description: e.target.value })} className="form-textarea" placeholder="Mục đích, đối tượng thụ hưởng, cách sử dụng quỹ…" />
                                {campaignErrors.description && <span className="text-[11px] text-destructive">{campaignErrors.description}</span>}
                            </label>
                            <div className="mt-5 flex justify-end gap-2">
                                <Button type="button" variant="outline" onClick={() => setCampaignModal(false)}>Hủy</Button>
                                <Button type="submit" disabled={campaignSubmitting}>
                                    {campaignSubmitting && <Loader2 className="h-4 w-4 animate-spin" />} Tạo chiến dịch
                                </Button>
                            </div>
                        </form>
                    </div>
                </div>
            )}
        </div>
    );
}

export default function SponsorConsolePage() {
    return (
        <Suspense fallback={<div className="flex min-h-[60vh] items-center justify-center"><Loader2 className="h-8 w-8 animate-spin text-muted-foreground" /></div>}>
            <SponsorConsolePageInner />
        </Suspense>
    );
}
