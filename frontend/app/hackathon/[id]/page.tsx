"use client";
import React, { useEffect, useState } from "react";
import Link from "next/link";
import {
    ArrowLeft, CalendarDays, CheckCircle2, FileCode2, Loader2, PlaySquare,
    Trophy, Users, ExternalLink,
} from "lucide-react";
import { hackathonService, type Hackathon } from "../../../src/services/hackathon.service";
import { authService } from "../../../src/services/auth.service";
import { toast } from "@/src/lib/toast";
import { BookmarkButton } from "@/components/ui/BookmarkButton";
import ContentShell from "@/components/ui/ContentShell";
import { HubTabBar } from "@/components/hubs/HubTabBar";

type TeamState = {
    id?: string;
    team_name?: string;
    status?: string;
    repo_url?: string | null;
    demo_video?: string | null;
} | null;

const STATUS_META: Record<string, { label: string; tone: string }> = {
    ongoing: { label: "Đang diễn ra", tone: "border-success/30 bg-success/10 text-success" },
    upcoming: { label: "Sắp mở đăng ký", tone: "border-primary/30 bg-primary/10 text-primary" },
    completed: { label: "Đã kết thúc", tone: "border-border bg-muted text-muted-foreground" },
};

function formatDay(value?: string | null): string {
    if (!value)
        return "—";
    const date = new Date(value);
    if (Number.isNaN(date.getTime()))
        return "—";
    return date.toLocaleDateString("vi-VN", { day: "2-digit", month: "2-digit", year: "numeric" });
}

/** Tách tiêu đề khỏi khối "Nguồn chính thức: … · Kiểm chứng: …" cuối mô tả. */
function splitDescription(raw?: string | null): { body: string; source?: string } {
    if (!raw)
        return { body: "" };
    const match = raw.match(/Nguồn chính thức:\s*(\S+)\s*·\s*Kiểm chứng:\s*([^\n]+)/i);
    const body = raw.replace(/\s*Nguồn chính thức:[\s\S]*$/i, "").trim();
    return { body, source: match?.[1] };
}

export default function HackathonDetailPage({ params }: { params: { id: string } }) {
    const hackathonId = params.id;
    const [hackathon, setHackathon] = useState<Hackathon | null>(null);
    const [loading, setLoading] = useState(true);
    const [notFound, setNotFound] = useState(false);
    const [teamName, setTeamName] = useState("");
    const [membersInput, setMembersInput] = useState("");
    const [submitting, setSubmitting] = useState(false);
    const [registeredTeam, setRegisteredTeam] = useState<TeamState>(null);
    const [repoUrl, setRepoUrl] = useState("");
    const [demoVideo, setDemoVideo] = useState("");
    const [submittingProject, setSubmittingProject] = useState(false);
    const isLoggedIn = authService.isLoggedIn();

    useEffect(() => {
        if (!hackathonId)
            return;
        let cancelled = false;
        (async () => {
            setLoading(true);
            try {
                const data = await hackathonService.getHackathonById(hackathonId);
                if (!cancelled)
                    setHackathon(((data as any)?.data ?? data) as Hackathon);
            }
            catch (error: any) {
                if (cancelled)
                    return;
                if (error?.status === 404 || error?.message === "Không tìm thấy cuộc thi")
                    setNotFound(true);
                else
                    toast.error(error?.message || "Không thể tải thông tin cuộc thi");
            }
            finally {
                if (!cancelled)
                    setLoading(false);
            }
        })();
        return () => { cancelled = true; };
    }, [hackathonId]);

    const requireLogin = () => {
        toast.error("Vui lòng đăng nhập để tiếp tục.");
        window.location.href = `/auth/login?redirect=/hackathon/${hackathonId}`;
    };

    const handleRegister = async (e: React.FormEvent) => {
        e.preventDefault();
        if (!isLoggedIn) {
            requireLogin();
            return;
        }
        if (!teamName.trim()) {
            toast.error("Tên đội không được để trống");
            return;
        }
        setSubmitting(true);
        try {
            const members = membersInput.split(",").map((m) => m.trim()).filter(Boolean);
            const result = await hackathonService.registerTeam({
                team_name: teamName.trim(),
                hackathon_id: hackathonId,
                members,
            });
            setRegisteredTeam(((result as any)?.data ?? result) as TeamState);
            toast.success("Đăng ký đội thi thành công.");
        }
        catch (error: any) {
            toast.error(error?.message || "Đăng ký thất bại");
        }
        finally {
            setSubmitting(false);
        }
    };

    const handleProjectSubmit = async (e: React.FormEvent) => {
        e.preventDefault();
        if (!registeredTeam?.id) {
            toast.error("Chưa có đội thi để nộp bài.");
            return;
        }
        if (!repoUrl.trim()) {
            toast.error("Link mã nguồn là bắt buộc");
            return;
        }
        setSubmittingProject(true);
        try {
            const result = await hackathonService.submitProject(registeredTeam.id, repoUrl.trim(), demoVideo.trim());
            toast.success((result as any)?.message || "Nộp sản phẩm dự thi thành công");
            setRegisteredTeam({ ...registeredTeam, status: "submitted", repo_url: repoUrl.trim(), demo_video: demoVideo.trim() });
        }
        catch (error: any) {
            toast.error(error?.message || "Nộp sản phẩm thất bại");
        }
        finally {
            setSubmittingProject(false);
        }
    };

    if (loading) {
        return (<ContentShell>
            <HubTabBar hubId="community"/>
            <div className="flex min-h-[50dvh] items-center justify-center">
              <Loader2 className="h-8 w-8 animate-spin text-muted-foreground"/>
            </div>
          </ContentShell>);
    }

    if (notFound || !hackathon) {
        return (<ContentShell>
            <HubTabBar hubId="community"/>
            <div className="card-surface mx-auto max-w-md space-y-4 p-8 text-center">
              <Trophy className="mx-auto h-10 w-10 text-muted-foreground/40"/>
              <h1 className="h2-section">Không tìm thấy cuộc thi</h1>
              <p className="text-sm text-foreground/60">Cuộc thi này không tồn tại hoặc đã bị gỡ.</p>
              <Link href="/hackathon" className="form-button mx-auto px-5">Xem danh sách cuộc thi</Link>
            </div>
          </ContentShell>);
    }

    const status = STATUS_META[hackathon.status] ?? { label: hackathon.status || "—", tone: "border-border bg-muted text-muted-foreground" };
    const isCompleted = hackathon.status === "completed";
    const { body, source } = splitDescription(hackathon.description);
    const dayCount = (() => {
        const start = new Date(hackathon.start_date).getTime();
        const end = new Date(hackathon.end_date).getTime();
        if (!Number.isFinite(start) || !Number.isFinite(end) || end < start)
            return null;
        return Math.max(1, Math.round((end - start) / 86_400_000));
    })();

    return (<ContentShell>
      <HubTabBar hubId="community"/>

      <Link href="/hackathon" className="group inline-flex w-fit items-center gap-1.5 text-xs font-semibold text-muted-foreground transition-colors hover:text-foreground">
        <ArrowLeft className="h-3.5 w-3.5 transition-transform group-hover:-translate-x-0.5"/>
        Danh sách cuộc thi
      </Link>

      <div className="grid grid-cols-1 items-start gap-6 lg:grid-cols-[minmax(0,1fr)_360px]">
        <div className="space-y-6">
          {/* Hero */}
          <section className="relative overflow-hidden rounded-2xl border border-border/80 bg-card p-6 sm:p-8">
            <div aria-hidden="true" className="pointer-events-none absolute -right-20 -top-24 h-56 w-56 rounded-full bg-primary/10 blur-3xl"/>
            <div className="relative flex flex-wrap items-start justify-between gap-4">
              <div className="min-w-0 space-y-3">
                <span className={`inline-flex rounded-full border px-3 py-1 text-[11px] font-bold uppercase tracking-wide ${status.tone}`}>
                  {status.label}
                </span>
                <h1 className="text-2xl font-bold leading-tight tracking-tight text-foreground sm:text-3xl">
                  {hackathon.title}
                </h1>
                <div className="flex flex-wrap items-center gap-x-5 gap-y-2 text-sm text-foreground/70">
                  <span className="inline-flex items-center gap-1.5">
                    <CalendarDays className="h-4 w-4 text-muted-foreground"/>
                    {formatDay(hackathon.start_date)} – {formatDay(hackathon.end_date)}
                  </span>
                  {dayCount && (<span className="inline-flex items-center gap-1.5">
                      <Trophy className="h-4 w-4 text-muted-foreground"/>
                      {dayCount} ngày thi
                    </span>)}
                  <span className="inline-flex items-center gap-1.5">
                    <Users className="h-4 w-4 text-muted-foreground"/>
                    Theo đội
                  </span>
                </div>
              </div>
              <BookmarkButton targetType="hackathon" targetId={hackathon.id} size="sm"/>
            </div>
          </section>

          {/* Thể lệ */}
          <section className="rounded-2xl border border-border/80 bg-card p-6 sm:p-8">
            <div className="mb-4 flex items-center justify-between gap-3 border-b border-border pb-3">
              <h2 className="flex items-center gap-2 text-base font-bold text-foreground">
                <FileCode2 className="h-4 w-4 text-primary"/>
                Thể lệ &amp; yêu cầu
              </h2>
              {source && (<a href={source} target="_blank" rel="noopener noreferrer" className="inline-flex shrink-0 items-center gap-1 text-[11px] font-semibold text-primary hover:underline">
                  Trang chính thức <ExternalLink className="h-3 w-3"/>
                </a>)}
            </div>
            {body ? (<div className="whitespace-pre-wrap text-sm leading-relaxed text-foreground/80">{body}</div>) : (<p className="text-sm text-foreground/55">
                Ban tổ chức chưa công bố thể lệ chi tiết cho cuộc thi này.
              </p>)}
          </section>
        </div>

        {/* Sidebar */}
        <aside className="space-y-4 lg:sticky lg:top-4">
          {registeredTeam ? (<section className="rounded-2xl border border-accent/30 bg-card p-5">
              <div className="mb-4 flex items-center gap-2.5">
                <CheckCircle2 className="h-5 w-5 shrink-0 text-success"/>
                <div className="min-w-0">
                  <p className="text-sm font-bold text-foreground">Đã đăng ký</p>
                  <p className="truncate text-xs text-muted-foreground">{registeredTeam.team_name}</p>
                </div>
              </div>

              {registeredTeam.status === "submitted" ? (<div className="space-y-2 rounded-xl border border-border bg-muted/40 p-3 text-xs">
                  <p className="flex items-center gap-1.5 font-semibold text-foreground">
                    <CheckCircle2 className="h-3.5 w-3.5 text-success"/> Bài dự thi đã nộp
                  </p>
                  {registeredTeam.repo_url && (<a href={registeredTeam.repo_url} target="_blank" rel="noreferrer" className="block truncate text-primary hover:underline">
                      {registeredTeam.repo_url}
                    </a>)}
                  {registeredTeam.demo_video && (<a href={registeredTeam.demo_video} target="_blank" rel="noreferrer" className="block truncate text-primary hover:underline">
                      {registeredTeam.demo_video}
                    </a>)}
                </div>) : (<form onSubmit={handleProjectSubmit} className="space-y-3">
                  <p className="text-xs leading-relaxed text-muted-foreground">
                    Trưởng nhóm nộp link mã nguồn và video demo để hoàn tất đăng ký.
                  </p>
                  <div>
                    <label htmlFor="repo" className="label-form mb-1 block">Link mã nguồn *</label>
                    <input id="repo" type="url" required value={repoUrl} onChange={(e) => setRepoUrl(e.target.value)} placeholder="https://github.com/doi-thi/du-an" className="form-input"/>
                  </div>
                  <div>
                    <label htmlFor="demo" className="label-form mb-1 block">Video demo</label>
                    <input id="demo" type="url" value={demoVideo} onChange={(e) => setDemoVideo(e.target.value)} placeholder="https://youtube.com/…" className="form-input"/>
                  </div>
                  <button type="submit" disabled={submittingProject || !repoUrl.trim()} className="inline-flex w-full items-center justify-center gap-2 rounded-xl bg-primary px-4 py-2.5 text-sm font-bold text-primary-foreground transition-colors hover:bg-primary/85 disabled:opacity-60">
                    {submittingProject ? <Loader2 className="h-4 w-4 animate-spin"/> : <PlaySquare className="h-4 w-4"/>}
                    Nộp sản phẩm
                  </button>
                </form>)}
            </section>) : isCompleted ? (<section className="rounded-2xl border border-border/80 bg-card p-6 text-center">
              <Trophy className="mx-auto mb-3 h-8 w-8 text-muted-foreground/40"/>
              <p className="text-sm font-bold text-foreground">Cuộc thi đã kết thúc</p>
              <p className="mt-1 text-xs text-muted-foreground">Kết quả sẽ được công bố trên trang cộng đồng.</p>
            </section>) : (<section className="rounded-2xl border border-border/80 bg-card p-5">
              <h2 className="mb-1 text-sm font-bold text-foreground">Đăng ký đội thi</h2>
              <p className="mb-4 text-xs text-muted-foreground">Chỉ trưởng nhóm thực hiện thao tác này.</p>
              <form onSubmit={handleRegister} className="space-y-3">
                <div>
                  <label htmlFor="team-name" className="label-form mb-1 block">Tên đội</label>
                  <input id="team-name" type="text" required value={teamName} onChange={(e) => setTeamName(e.target.value)} placeholder="VD: Tech Innovators" className="form-input"/>
                </div>
                <div>
                  <label htmlFor="team-members" className="label-form mb-1 block">Email thành viên</label>
                  <textarea id="team-members" rows={3} value={membersInput} onChange={(e) => setMembersInput(e.target.value)} placeholder="a@truong.edu.vn, b@truong.edu.vn" className="form-textarea"/>
                  <p className="mt-1 text-[11px] leading-relaxed text-muted-foreground">
                    Cách nhau bằng dấu phẩy, không gồm email của bạn.
                  </p>
                </div>
                <button type="submit" disabled={submitting} className="inline-flex w-full items-center justify-center gap-2 rounded-xl bg-primary px-4 py-2.5 text-sm font-bold text-primary-foreground transition-colors hover:bg-primary/85 disabled:opacity-60">
                  {submitting && <Loader2 className="h-4 w-4 animate-spin"/>}
                  Xác nhận đăng ký
                </button>
              </form>
            </section>)}

          <section className="rounded-2xl border border-border/80 bg-card p-5">
            <h2 className="mb-3 text-[11px] font-bold uppercase tracking-wider text-muted-foreground">Thông tin cuộc thi</h2>
            <dl className="space-y-2 text-xs">
              <div className="flex justify-between gap-3">
                <dt className="text-muted-foreground">Bắt đầu</dt>
                <dd className="font-semibold text-foreground">{formatDay(hackathon.start_date)}</dd>
              </div>
              <div className="flex justify-between gap-3">
                <dt className="text-muted-foreground">Kết thúc</dt>
                <dd className="font-semibold text-foreground">{formatDay(hackathon.end_date)}</dd>
              </div>
              <div className="flex justify-between gap-3">
                <dt className="text-muted-foreground">Hình thức</dt>
                <dd className="font-semibold text-foreground">Theo đội</dd>
              </div>
            </dl>
          </section>
        </aside>
      </div>
    </ContentShell>);
}
