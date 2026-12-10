"use client";
import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { careerService } from '../../../src/services/career.service';
import { authService } from '../../../src/services/auth.service';
import { MapPin, Briefcase, Building2, ChevronRight, Calendar, FileUp, Send, CheckCircle2, Loader2 } from 'lucide-react';
import { CardSkeleton } from '../../../src/components/ui/Skeleton';
import { BookmarkButton } from '@/components/ui/BookmarkButton';
import { HubTabBar } from '@/components/hubs/HubTabBar';
import ContentShell from '@/components/ui/ContentShell';
import SectionHeader from '@/components/ui/SectionHeader';
import SearchInput from '@/components/ui/SearchInput';
import EmptyState from '@/components/ui/EmptyState';
import { Button } from '@/components/ui/button';
import { DetailPopup } from '@/components/ui/DetailPopup';
import { toast } from '@/src/lib/toast';

type Job = {
    id: string;
    title: string;
    description?: string;
    company_name?: string;
    location?: string;
    job_type?: string;
    salary_range?: string;
    required_skills?: string[];
    experience_level?: string;
    application_deadline?: string | null;
    created_at?: string;
};

const JOB_TYPE_LABEL: Record<string, string> = {
    full_time: 'Toàn thời gian',
    part_time: 'Bán thời gian',
    internship: 'Thực tập',
    freelance: 'Freelance',
    contract: 'Hợp đồng',
    course: 'Khoá học',
};

export default function JobsPage() {
    const [jobs, setJobs] = useState<Job[]>([]);
    const [loading, setLoading] = useState(true);
    const [keyword, setKeyword] = useState('');
    const [location, setLocation] = useState('');
    const [selectedJob, setSelectedJob] = useState<Job | null>(null);
    const [coverLetter, setCoverLetter] = useState('');
    const [cvFile, setCvFile] = useState<File | null>(null);
    const [applying, setApplying] = useState(false);
    const [applied, setApplied] = useState(false);

    const openJob = (job: Job) => {
        setSelectedJob(job);
        setCoverLetter('');
        setCvFile(null);
        setApplied(false);
    };

    const fetchJobs = useCallback(async (params: { keyword?: string; location?: string } = {}) => {
        try {
            setLoading(true);
            const data = await careerService.searchJobs({
                keyword: params.keyword || '',
                location: params.location || '',
                job_type: '',
            });
            const payload = data?.data ?? data;
            setJobs(payload?.jobs || []);
        }
        catch (err) {
            console.error('Error fetching jobs:', err);
            setJobs([]);
        }
        finally {
            setLoading(false);
        }
    }, []);

    useEffect(() => {
        const urlParams = new URLSearchParams(window.location.search);
        const skill = urlParams.get('skill') || urlParams.get('keyword') || '';
        if (skill) {
            setKeyword(skill);
            fetchJobs({ keyword: skill });
            return;
        }
        fetchJobs();
    }, [fetchJobs]);

    // Deep-link `?job=<id>` (vd. từ bảng điều khiển Hướng nghiệp) mở popup chi
    // tiết thay vì điều hướng sang trang riêng (§50.6).
    useEffect(() => {
        const jobId = new URLSearchParams(window.location.search).get('job');
        if (!jobId) return;
        const found = jobs.find((j) => String(j.id) === jobId);
        if (found) {
            openJob(found);
            return;
        }
        (async () => {
            try {
                const data = await careerService.getJobById(jobId);
                const job = data?.data ?? data;
                if (job && job.id) openJob(job as Job);
            }
            catch { /* popup không mở được thì danh sách vẫn dùng bình thường */ }
        })();
        // eslint-disable-next-line react-hooks/exhaustive-deps
    }, [jobs]);

    const filteredJobs = useMemo(() => {
        const k = keyword.trim().toLowerCase();
        const loc = location.trim().toLowerCase();
        return jobs.filter((job) => {
            const haystack = `${job.title || ''} ${job.company_name || ''} ${job.description || ''}`.toLowerCase();
            const matchesKeyword = !k || haystack.includes(k);
            const matchesLocation = !loc || (job.location || '').toLowerCase().includes(loc);
            return matchesKeyword && matchesLocation;
        });
    }, [jobs, keyword, location]);

    const handleApply = async (e: React.FormEvent) => {
        e.preventDefault();
        if (!selectedJob) return;
        if (!authService.isLoggedIn()) {
            toast.error('Vui lòng đăng nhập để ứng tuyển.');
            window.location.href = '/auth/login?redirect=/career/jobs';
            return;
        }
        try {
            setApplying(true);
            let resume_url = '';
            if (cvFile) {
                const { uploadResume } = careerService;
                const uploaded = await uploadResume(cvFile);
                resume_url = uploaded?.url || '';
            }
            await careerService.applyToJob({
                job_id: selectedJob.id,
                cover_letter: coverLetter,
                resume_url,
            });
            setApplied(true);
            toast.success('Đã gửi hồ sơ ứng tuyển. Nhà tuyển dụng sẽ liên hệ nếu phù hợp.');
        }
        catch (err: any) {
            toast.error(err?.message || 'Không gửi được hồ sơ ứng tuyển. Vui lòng thử lại.');
        }
        finally {
            setApplying(false);
        }
    };

    return (<ContentShell>
      <HubTabBar hubId="career"/>
      <SectionHeader title="Việc làm & Khoá học" subtitle="Khám phá vị trí việc làm, khoá học phù hợp với định hướng nghề nghiệp của bạn." icon={Briefcase} right={<span className="text-xs text-muted-foreground">{filteredJobs.length} vị trí</span>}/>

      <div className="flex flex-col gap-3 sm:flex-row">
        <div className="flex-1"><SearchInput value={keyword} onChange={setKeyword} placeholder="Tìm vị trí, công ty, kỹ năng..."/></div>
        <div className="relative sm:w-64">
          <MapPin aria-hidden="true" className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-foreground/40"/>
          <input type="text" value={location} onChange={(e) => setLocation(e.target.value)} placeholder="Địa điểm"
            className="w-full rounded-2xl border border-border/80 bg-card py-3 pl-10 pr-3 text-sm text-foreground placeholder:text-foreground/40 shadow-sm focus:border-foreground/40 focus:outline-none focus:ring-2 focus:ring-ring/20"/>
        </div>
      </div>

      <div className="space-y-3">
        {loading ? (<><CardSkeleton /><CardSkeleton /><CardSkeleton /></>) : filteredJobs.length > 0 ? (filteredJobs.map((job) => (
          <div key={job.id} role="button" tabIndex={0} onClick={() => openJob(job)} onKeyDown={(e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); openJob(job); } }} className="group block w-full cursor-pointer text-left focus:outline-none focus-visible:ring-2 focus-visible:ring-ring/30 rounded-2xl">
            <div className="relative flex items-center justify-between gap-4 rounded-2xl border border-border/80 bg-card p-5 shadow-orvel transition-all hover:border-foreground/20 hover:shadow-pop">
              <BookmarkButton targetType="job" targetId={job.id} size="sm" className="absolute right-3 top-3 z-20"/>
              <div className="flex min-w-0 items-start gap-4">
                <span className="hidden h-14 w-14 shrink-0 items-center justify-center rounded-xl border border-border bg-secondary text-foreground/70 sm:flex" aria-hidden="true">
                  <Briefcase className="h-5 w-5"/>
                </span>
                <div className="min-w-0 space-y-2.5">
                  <div className="flex flex-wrap items-center gap-2 pr-8">
                    <span className="rounded-md border border-border bg-secondary px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider text-foreground/70">
                      {JOB_TYPE_LABEL[job.job_type || ''] || String(job.job_type || 'full time').replace('_', ' ')}
                    </span>
                    <h3 className="text-base font-bold text-foreground transition-colors group-hover:text-foreground/70">{job.title}</h3>
                  </div>
                  <div className="flex flex-wrap gap-x-4 gap-y-1 text-xs text-muted-foreground">
                    <span className="inline-flex items-center gap-1"><Building2 className="h-3.5 w-3.5"/>{job.company_name || 'Đang cập nhật'}</span>
                    <span className="inline-flex items-center gap-1"><MapPin className="h-3.5 w-3.5"/>{job.location || 'Toàn quốc'}</span>
                    <span className="inline-flex items-center gap-1 font-semibold text-foreground/80"><Briefcase className="h-3.5 w-3.5"/>{job.salary_range || 'Thoả thuận'}</span>
                  </div>
                  {job.required_skills && job.required_skills.length > 0 && (
                    <div className="flex flex-wrap gap-1.5">
                      {job.required_skills.slice(0, 3).map((skill) => (
                        <span key={skill} className="rounded border border-border bg-card px-2 py-0.5 text-[10px] text-muted-foreground">{skill}</span>
                      ))}
                    </div>
                  )}
                </div>
              </div>
              <ChevronRight size={26} strokeWidth={1.2} className="shrink-0 text-muted-foreground transition-all group-hover:translate-x-0.5 group-hover:text-foreground"/>
            </div>
          </div>
        ))) : (<EmptyState title="Chưa có vị trí phù hợp" description="Dữ liệu việc làm được cập nhật tự động mỗi ngày. Thử từ khoá hoặc địa điểm khác."/>)}
      </div>

      {selectedJob && (<DetailPopup open={!!selectedJob} onClose={() => setSelectedJob(null)} title={selectedJob.title} subtitle={<span className="inline-flex items-center gap-1.5"><Building2 className="h-3.5 w-3.5"/>{selectedJob.company_name || 'Đang cập nhật'}</span>} maxWidth="2xl">
          <div className="space-y-5 text-sm">
            <div className="flex flex-wrap gap-2">
              <span className="inline-flex items-center gap-1.5 rounded-full border border-border bg-secondary px-2.5 py-1 text-[11px] font-semibold text-foreground/70">
                <Briefcase className="h-3.5 w-3.5"/>{JOB_TYPE_LABEL[selectedJob.job_type || ''] || selectedJob.job_type}
              </span>
              <span className="inline-flex items-center gap-1.5 rounded-full border border-border bg-secondary px-2.5 py-1 text-[11px] font-semibold text-foreground/70">
                <MapPin className="h-3.5 w-3.5"/>{selectedJob.location || 'Toàn quốc'}
              </span>
              <span className="inline-flex items-center gap-1.5 rounded-full border border-border bg-secondary px-2.5 py-1 text-[11px] font-semibold text-foreground/70">
                <Briefcase className="h-3.5 w-3.5"/>{selectedJob.salary_range || 'Thoả thuận'}
              </span>
              {selectedJob.application_deadline && (
                <span className="inline-flex items-center gap-1.5 rounded-full border border-border bg-secondary px-2.5 py-1 text-[11px] font-semibold text-foreground/70">
                  <Calendar className="h-3.5 w-3.5"/>Hạn: {new Date(selectedJob.application_deadline).toLocaleDateString('vi-VN')}
                </span>
              )}
            </div>

            <section className="space-y-2">
              <h3 className="text-sm font-bold text-foreground">Mô tả công việc</h3>
              <p className="whitespace-pre-wrap leading-relaxed text-foreground/70">{selectedJob.description || 'Chưa có mô tả chi tiết.'}</p>
            </section>

            {selectedJob.required_skills && selectedJob.required_skills.length > 0 && (
              <section className="space-y-2">
                <h3 className="text-sm font-bold text-foreground">Kỹ năng yêu cầu</h3>
                <div className="flex flex-wrap gap-1.5">
                  {selectedJob.required_skills.map((skill) => (
                    <span key={skill} className="rounded-lg border border-border bg-card px-2.5 py-1 text-[11px] font-medium text-foreground/70">{skill}</span>
                  ))}
                </div>
              </section>
            )}

            <div className="border-t border-border pt-4">
              {applied ? (
                <div className="space-y-2 rounded-xl border border-success/30 bg-success/10 p-4 text-center">
                  <CheckCircle2 className="mx-auto h-6 w-6 text-success"/>
                  <p className="text-sm font-bold text-foreground">Đã gửi hồ sơ ứng tuyển</p>
                  <p className="text-[11px] text-foreground/60">Nhà tuyển dụng sẽ liên hệ nếu hồ sơ phù hợp.</p>
                </div>
              ) : (
                <form onSubmit={handleApply} className="space-y-3">
                  <div>
                    <label htmlFor={`cover-${selectedJob.id}`} className="mb-1.5 block text-[11px] font-bold uppercase tracking-wide text-muted-foreground">Thư giới thiệu</label>
                    <textarea id={`cover-${selectedJob.id}`} rows={3} value={coverLetter} onChange={(e) => setCoverLetter(e.target.value)} placeholder="Giới thiệu ngắn gọn về bản thân..." disabled={applying}
                      className="w-full resize-none rounded-xl border border-border bg-card px-3.5 py-2.5 text-sm focus:border-primary focus:outline-none"/>
                  </div>
                  <div>
                    <label className="mb-1.5 block text-[11px] font-bold uppercase tracking-wide text-muted-foreground">CV (PDF)</label>
                    <label className="flex cursor-pointer items-center gap-2 rounded-xl border border-dashed border-border bg-card px-3.5 py-2.5 text-xs text-muted-foreground transition-colors hover:border-foreground/30">
                      <FileUp className="h-4 w-4"/>
                      <span className="truncate">{cvFile ? cvFile.name : 'Chọn tệp CV (không bắt buộc)'}</span>
                      <input type="file" accept=".pdf" className="hidden" onChange={(e) => setCvFile(e.target.files?.[0] || null)} disabled={applying}/>
                    </label>
                  </div>
                  <Button type="submit" disabled={applying} className="w-full rounded-xl py-3 text-sm font-bold">
                    {applying ? (<><Loader2 className="mr-2 h-4 w-4 animate-spin"/>Đang gửi...</>) : (<><Send className="mr-2 h-4 w-4"/>Nộp hồ sơ ứng tuyển</>)}
                  </Button>
                </form>
              )}
            </div>
          </div>
        </DetailPopup>)}
    </ContentShell>);
}
