"use client";
import { HubTabBar } from "@/components/hubs/HubTabBar";
import React, { useEffect, useState } from 'react';
import { ClipboardList, ArrowRight, Loader2, Calendar, CheckCircle2, Send } from 'lucide-react';
import { surveyService, Survey } from '../../src/services/survey.service';
import { authService } from '../../src/services/auth.service';
import { toast } from "@/src/lib/toast";
import ContentShell from '@/components/ui/ContentShell';
import SectionHeader from '@/components/ui/SectionHeader';
import EmptyState from '@/components/ui/EmptyState';
import { DetailPopup } from '@/components/ui/DetailPopup';
import { Button } from '@/components/ui/button';

export default function SurveysPage() {
    const [surveys, setSurveys] = useState<Survey[]>([]);
    const [loading, setLoading] = useState(true);
    const [selected, setSelected] = useState<Survey | null>(null);
    const [detailLoading, setDetailLoading] = useState(false);
    const [answers, setAnswers] = useState<Record<number, any>>({});
    const [submitting, setSubmitting] = useState(false);
    const [isCompleted, setIsCompleted] = useState(false);

    useEffect(() => {
        fetchSurveys();
    }, []);

    const fetchSurveys = async () => {
        try {
            setLoading(true);
            const data = await surveyService.getSurveys();
            setSurveys((data as any).data || (Array.isArray(data) ? data : []) || []);
        }
        catch (error: any) {
            toast.error('Lỗi khi tải danh sách khảo sát');
        }
        finally {
            setLoading(false);
        }
    };

    const openSurvey = async (survey: Survey) => {
        setSelected(survey);
        setAnswers({});
        setIsCompleted(false);
        if ((survey as any).questions_json) return;
        try {
            setDetailLoading(true);
            const data = await surveyService.getSurveyById(survey.id);
            const full = (data as any)?.data ?? data;
            if (full && full.id) setSelected(full);
        }
        catch {
            toast.error('Không tải được nội dung khảo sát');
        }
        finally {
            setDetailLoading(false);
        }
    };

    const closeSurvey = () => {
        setSelected(null);
        setAnswers({});
        setIsCompleted(false);
    };

    const handleAnswerChange = (index: number, answer: any) => {
        setAnswers((prev) => ({ ...prev, [index]: answer }));
    };

    const handleSubmit = async (e: React.FormEvent) => {
        e.preventDefault();
        if (!selected) return;
        if (!authService.isLoggedIn()) {
            toast.error('Vui lòng đăng nhập để nộp khảo sát.');
            window.location.href = `/auth/login?redirect=/surveys`;
            return;
        }
        try {
            setSubmitting(true);
            const result = await surveyService.submitResponse(selected.id, answers);
            toast.success(result?.message || 'Đã gửi câu trả lời.');
            setIsCompleted(true);
        }
        catch (error: any) {
            toast.error(error.message || 'Gửi khảo sát thất bại.');
        }
        finally {
            setSubmitting(false);
        }
    };

    const questions: any[] = selected?.questions_json || [];

    return (<ContentShell>
      <HubTabBar hubId="community"/>
      <SectionHeader title="Ý kiến đóng góp" subtitle="Lắng nghe tiếng nói của học sinh, sinh viên để cải thiện chất lượng giáo dục và hoạt động cộng đồng." icon={ClipboardList} right={<span className="text-xs text-muted-foreground">{surveys.length} khảo sát</span>}/>

      {loading ? (<div className="flex justify-center py-16"><Loader2 className="h-8 w-8 animate-spin text-muted-foreground"/></div>) : surveys.length > 0 ? (
        <div className="card-grid">
          {surveys.map((survey) => {
            const isOpen = survey.status === 'open';
            return (
              <button key={survey.id} type="button" onClick={() => openSurvey(survey)} className="card-surface card-equal group cursor-pointer overflow-hidden text-left focus:outline-none focus-visible:ring-2 focus-visible:ring-ring/30">
                <div className="flex flex-1 flex-col p-5">
                  <div className="mb-4 flex items-start justify-between gap-3">
                    <span className="icon-tile">
                      <ClipboardList className="h-4 w-4"/>
                    </span>
                    <span className={`rounded-md border px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider ${isOpen ? 'border-success/20 bg-success/10 text-success' : 'border-border bg-muted text-muted-foreground'}`}>
                      {isOpen ? 'ĐANG MỞ' : survey.status === 'closed' ? 'ĐÃ ĐÓNG' : (survey.status || 'KHÔNG RÕ')}
                    </span>
                  </div>
                  <h3 className="line-clamp-2 text-base font-bold leading-snug text-foreground transition-colors group-hover:text-foreground/70">{survey.title}</h3>
                  <p className="mt-1.5 line-clamp-2 flex-1 text-xs leading-relaxed text-foreground/55">
                    {survey.description || 'Chia sẻ ý kiến của bạn về hoạt động giáo dục và cộng đồng.'}
                  </p>
                  <div className="card-footer mt-4 text-xs text-muted-foreground">
                    <span className="inline-flex items-center gap-1.5"><Calendar className="h-3.5 w-3.5"/>{new Date(survey.created_at).toLocaleDateString('vi-VN')}</span>
                    <span className="inline-flex items-center gap-1 font-bold text-primary">Tham gia <ArrowRight className="h-3.5 w-3.5"/></span>
                  </div>
                </div>
              </button>);
        })}
        </div>) : (<EmptyState icon={<ClipboardList className="h-7 w-7 text-foreground/30"/>} title="Chưa có khảo sát nào" description="Các cuộc khảo sát sẽ xuất hiện tại đây khi được mở."/>)}

      {selected && (<DetailPopup open={!!selected} onClose={closeSurvey} title={selected.title} subtitle={selected.status === 'open' ? 'Đang mở' : selected.status === 'closed' ? 'Đã đóng' : undefined} maxWidth="2xl">
          {isCompleted ? (
            <div className="space-y-4 py-4 text-center">
              <CheckCircle2 className="mx-auto h-10 w-10 text-success"/>
              <p className="text-base font-bold text-foreground">Khảo sát hoàn tất</p>
              <p className="text-xs text-foreground/60">Cảm ơn bạn đã dành thời gian đóng góp ý kiến.</p>
              <Button onClick={closeSurvey} className="w-full rounded-xl py-3 text-sm font-bold">Đóng</Button>
            </div>
          ) : detailLoading ? (
            <div className="flex justify-center py-12"><Loader2 className="h-8 w-8 animate-spin text-muted-foreground"/></div>
          ) : questions.length === 0 ? (
            <p className="py-8 text-center text-sm text-foreground/60">Khảo sát này chưa có câu hỏi.</p>
          ) : (
            <form onSubmit={handleSubmit} className="space-y-5">
              {questions.map((q: any, index: number) => (
                <div key={index} className="rounded-xl border border-border bg-card/60 p-4">
                  <h3 className="mb-3 text-sm font-bold text-foreground">
                    <span className="mr-1.5 text-primary">Câu {index + 1}.</span>
                    {q.text || q.question}
                  </h3>
                  {q.type === 'text' || !q.options ? (
                    <textarea required rows={3} value={answers[index] || ''} onChange={(e) => handleAnswerChange(index, e.target.value)} placeholder="Nhập câu trả lời của bạn..." className="form-textarea"/>
                  ) : (
                    <div className="space-y-2">
                      {q.options.map((opt: string, i: number) => (
                        <label key={i} className={`flex cursor-pointer items-center gap-3 rounded-lg border p-3 transition-colors ${answers[index] === opt ? 'border-primary/50 bg-primary/10' : 'border-border bg-card hover:border-foreground/25'}`}>
                          <input type="radio" name={`q_${index}`} value={opt} checked={answers[index] === opt} onChange={(e) => handleAnswerChange(index, e.target.value)} required className="h-4 w-4 accent-primary"/>
                          <span className="text-sm text-foreground/80">{opt}</span>
                        </label>
                      ))}
                    </div>
                  )}
                </div>
              ))}
              <p className="text-[11px] text-foreground/50">Bằng việc nộp khảo sát, bạn đồng ý cung cấp các thông tin trên cho EduMap phục vụ mục đích phân tích.</p>
              <Button type="submit" disabled={submitting} className="w-full rounded-xl py-3 text-sm font-bold">
                {submitting ? (<><Loader2 className="mr-2 h-4 w-4 animate-spin"/>Đang gửi...</>) : (<><Send className="mr-2 h-4 w-4"/>Gửi câu trả lời</>)}
              </Button>
            </form>
          )}
        </DetailPopup>)}
    </ContentShell>);
}
