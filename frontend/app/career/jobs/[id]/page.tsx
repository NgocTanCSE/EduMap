"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import React, { useState, useEffect } from 'react';
import { useParams, useRouter } from 'next/navigation';
import { careerService } from '../../../../src/services/career.service';
import { Building2, MapPin, Briefcase, Calendar, ArrowLeft, Send, FileUp, CheckCircle2, X } from 'lucide-react';
import Link from 'next/link';
import { toast } from "@/src/lib/toast";
import { BookmarkButton } from '@/components/ui/BookmarkButton';
export default function JobDetailPage() {
    const params = useParams();
    const router = useRouter();
    const [job, setJob] = useState<any>(null);
    const [loading, setLoading] = useState(true);
    const [applying, setApplying] = useState(false);
    const [applied, setApplied] = useState(false);
    const [applicationCode, setApplicationCode] = useState('');
    const [coverLetter, setCoverLetter] = useState('');
    const [cvFile, setCvFile] = useState<File | null>(null);
    const [showApplyModal, setShowApplyModal] = useState(false);
    useEffect(() => {
        if (params.id) {
            fetchJobDetails();
        }
    }, [params.id]);
    const fetchJobDetails = async () => {
        try {
            setLoading(true);
            const data = await careerService.getJobById(params.id as string);
            setJob(data?.data ?? data);
        }
        catch (err) {
            console.error('Error fetching job details:', err);
        }
        finally {
            setLoading(false);
        }
    };
    const handleApply = async (e: React.FormEvent) => {
        e.preventDefault();
        try {
            setApplying(true);
            let resume_url = '';
            if (cvFile) {
                const formData = new FormData();
                formData.append('file', cvFile);
                const { url } = await careerService.uploadResume(cvFile);
                resume_url = url;
            }
            const result = await careerService.applyToJob({
                job_id: job.id,
                cover_letter: coverLetter,
                resume_url: resume_url
            });
            const resultId = result?.id ? String(result.id) : '';
            setApplicationCode(resultId ? resultId.slice(0, 8).toUpperCase() : '');
            setApplied(true);
            setShowApplyModal(false);
            toast.success('Đã gửi hồ sơ ứng tuyển. Nhà tuyển dụng sẽ liên hệ nếu phù hợp.');
        }
        catch (err: any) {
            toast.error(err?.message || 'Không gửi được hồ sơ ứng tuyển. Vui lòng thử lại.');
        }
        finally {
            setApplying(false);
        }
    };
    if (loading)
        return <div className="text-foreground text-center mt-20">Đang tải thông tin việc làm...</div>;
    if (!job)
        return <div className="text-foreground text-center mt-20">Không tìm thấy việc làm này.</div>;
    return (<div className="min-h-dvh bg-background text-foreground px-4 py-6 sm:px-6 sm:py-8">
      <div className="w-full mx-auto space-y-8">

        <Link href="/career/jobs" className="flex items-center gap-2 text-muted-foreground/60 hover:text-foreground transition-colors mb-4">
            <ArrowLeft size={16}/> Quay lại danh sách việc làm
        </Link>

        <header className="bg-card border border-border p-8 rounded-xl space-y-6">
            <div className="flex justify-between items-start gap-4">
                <div className="space-y-4">
                    <div className="flex items-center gap-2">
                        <span className="bg-secondary text-foreground/70 text-[10px] font-semibold uppercase tracking-widest px-3 py-1 rounded-full border border-border">
                            {job.job_type.replace('_', ' ')}
                        </span>
                    </div>
                    <h1 className="text-2xl font-semibold">{job.title}</h1>
                    <div className="flex flex-wrap gap-6 text-muted-foreground/60">
                        <div className="flex items-center gap-2">
                            <Building2 size={20} className="text-muted-foreground"/>
                            <span className="font-bold text-muted-foreground/70">{job.company_name}</span>
                        </div>
                        <div className="flex items-center gap-2">
                            <MapPin size={20} className="text-muted-foreground"/>
                            <span>{job.location}</span>
                        </div>
                        <div className="flex items-center gap-2">
                            <Briefcase size={20} className="text-muted-foreground"/>
                            <span className="text-foreground font-bold">{job.salary_range}</span>
                        </div>
                    </div>
                </div>
                <div className="flex items-center gap-3">
                  <BookmarkButton targetType="job" targetId={job.id} size="sm"/>
                  {job.views > 0 && (<div className="text-right">
                        <p className="text-xs text-muted-foreground uppercase font-semibold">Views</p>
                        <p className="text-2xl font-semibold text-foreground">{job.views}</p>
                    </div>)}
                </div>
            </div>
        </header>

        <div className="grid grid-cols-1 md:grid-cols-3 gap-8">
            <div className="md:col-span-2 space-y-8">
                <section className="bg-card/50 border border-border p-8 rounded-xl space-y-4">
                    <h2 className="text-xl font-bold border-b border-border pb-2">Mô tả công việc</h2>
                    <p className="text-muted-foreground/60 leading-relaxed whitespace-pre-wrap">{job.description}</p>
                </section>

                <section className="bg-card/50 border border-border p-8 rounded-xl space-y-4">
                    <h2 className="text-xl font-bold border-b border-border pb-2">Kỹ năng yêu cầu</h2>
                    <div className="flex flex-wrap gap-3">
                        {job.required_skills?.map((skill: string) => (<span key={skill} className="bg-card text-foreground px-4 py-2 rounded-xl border border-border font-medium">
                                {skill}
                            </span>))}
                    </div>
                </section>
            </div>

            <div className="space-y-6">
                {!applied ? (<aside className="bg-card border border-border p-8 rounded-xl space-y-6 text-center sticky top-8">
                        <h2 className="text-2xl font-semibold">Ứng tuyển ngay</h2>
                        <p className="text-xs text-muted-foreground/60">
                            Gửi hồ sơ ứng tuyển cùng CV và thư giới thiệu.
                        </p>
                        <button onClick={() => setShowApplyModal(true)} className="w-full bg-primary hover:bg-primary/90 py-4 rounded-lg font-semibold text-primary-foreground flex items-center justify-center gap-2 transition-all shadow-lg active:scale-[0.98]">
                            <Send size={18}/> Nộp hồ sơ ứng tuyển
                        </button>
                    </aside>) : (<aside className="bg-secondary border border-border p-8 rounded-xl space-y-4 text-center">
                        <div className="w-16 h-16 bg-success/10 rounded-full flex items-center justify-center mx-auto mb-4">
                            <CheckCircle2 size={32} className="text-success"/>
                        </div>
                        <h2 className="text-2xl font-semibold text-foreground">Đã gửi hồ sơ ứng tuyển</h2>
                        <p className="text-muted-foreground/60 text-sm">Hồ sơ của bạn đã được gửi tới {job.company_name || 'nhà tuyển dụng'}. Bạn có thể theo dõi trạng thái trong trang hồ sơ cá nhân.</p>
                        {applicationCode && (
                            <p className="text-xs text-muted-foreground/60">
                                Mã hồ sơ: <span className="font-mono font-bold text-foreground">{applicationCode}</span>
                            </p>
                        )}
                        <p className="text-[11px] text-muted-foreground/70">Nếu nhà tuyển dụng thấy phù hợp, họ sẽ liên hệ với bạn qua thông tin trong hồ sơ EduMap.</p>
                        <Link href="/career/jobs" className="block w-full bg-card py-3 rounded-xl font-bold mt-4">
                            Quay lại danh sách việc làm
                        </Link>
                    </aside>)}

                <div className="bg-card/30 border border-border p-6 rounded-lg space-y-2">
                    <h4 className="text-xs font-bold text-muted-foreground uppercase tracking-widest">Mô tả công việc</h4>
                    <div className="flex items-center gap-2 text-sm text-muted-foreground/60">
                        <Calendar size={16}/>
                        <span>Posted on {job.created_at ? new Date(job.created_at).toLocaleDateString() : 'N/A'}</span>
                    </div>
                </div>
            </div>
        </div>

        {showApplyModal && (<div className="fixed inset-0 z-modal flex items-center justify-center bg-black/80 backdrop-blur-sm p-4 animate-in fade-in">
            <div className="bg-card border border-border rounded-xl p-8 max-w-2xl w-full shadow-lg relative">
              <button onClick={() => setShowApplyModal(false)} className="absolute top-6 right-6 text-muted-foreground/60 hover:text-foreground">
                <X className="w-5 h-5"/>
              </button>
              <h3 className="text-2xl font-bold mb-2 flex items-center gap-2">
                <Send className="text-muted-foreground w-5 h-5"/> Nộp hồ sơ ứng tuyển
              </h3>
              <p className="text-sm text-foreground/70 mb-6 font-bold">{job.title}</p>

              <form onSubmit={handleApply} className="space-y-4">
                <div>
                  <label className="block text-xs font-bold text-muted-foreground/60 uppercase tracking-widest mb-2">
                    Thư giới thiệu (Cover Letter)
                  </label>
                  <textarea placeholder="Giới thiệu ngắn gọn về bản thân..." className="w-full bg-card/40 border border-border rounded-xl p-4 text-sm focus:outline-none focus:ring-1 focus:ring-primary min-h-[120px]" value={coverLetter} onChange={e => setCoverLetter(e.target.value)} disabled={applying}/>
                </div>

                <div>
                  <label className="block text-xs font-bold text-muted-foreground/60 uppercase tracking-widest mb-2">
                    Upload CV (PDF)
                  </label>
                  <div className="relative group">
                    <input type="file" accept=".pdf" className="absolute inset-0 w-full h-full opacity-0 cursor-pointer z-10" onChange={e => setCvFile(e.target.files?.[0] || null)} disabled={applying}/>
                    <div className="bg-card/40 border border-dashed border-border rounded-xl p-4 flex flex-col items-center gap-2 group-hover:border-foreground/20 transition-all">
                      <FileUp className="text-muted-foreground group-hover:text-foreground"/>
                      <span className="text-xs text-muted-foreground/60">
                        {cvFile ? cvFile.name : "Select your CV file"}
                      </span>
                    </div>
                  </div>
                </div>

                <button type="submit" disabled={applying} className="w-full bg-primary hover:bg-primary/90 py-4 rounded-lg font-semibold text-primary-foreground flex items-center justify-center gap-2 transition-all shadow-lg active:scale-[0.98] disabled:opacity-50">
                  {applying ? "Đang gửi..." : <><Send size={18}/> Gửi hồ sơ</>}
                </button>
              </form>
            </div>
          </div>)}

      </div>
    </div>);
}
