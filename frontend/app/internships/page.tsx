"use client";
import { useEffect, useState } from 'react';
import { Briefcase, MapPin, DollarSign, Clock, ArrowUpRight, Building2, Send, Loader2, CheckCircle2 } from 'lucide-react';
import { internshipService, Internship } from '../../src/services/internship.service';
import { toast } from "@/src/lib/toast";
import ContentShell from '@/components/ui/ContentShell';
import SectionHeader from '@/components/ui/SectionHeader';
import SearchInput from '@/components/ui/SearchInput';
import { Card, CardContent } from '@/components/ui/card';
import Skeleton from '@/components/ui/skeleton';
import EmptyState from '@/components/ui/EmptyState';
import { BookmarkButton } from '@/components/ui/BookmarkButton';
import Pagination from '@/components/ui/Pagination';
import { HubTabBar } from '@/components/hubs/HubTabBar';
import MediaImage from "@/components/ui/MediaImage";
import { DetailPopup } from '@/components/ui/DetailPopup';
import { Button } from '@/components/ui/button';
import { authService } from '../../src/services/auth.service';
export default function InternshipPage() {
    const [internships, setInternships] = useState<Internship[]>([]);
    const [loading, setLoading] = useState(true);
    const [searchTerm, setSearchTerm] = useState('');
    const [currentPage, setCurrentPage] = useState(1);
    const pageSize = 8;
    const [selected, setSelected] = useState<Internship | null>(null);
    const [coverLetter, setCoverLetter] = useState('');
    const [applying, setApplying] = useState(false);
    const [appliedResult, setAppliedResult] = useState<any>(null);
    const openInternship = (job: Internship) => {
        setSelected(job);
        setCoverLetter('');
        setAppliedResult(null);
    };
    const handleApply = async (e: React.FormEvent) => {
        e.preventDefault();
        if (!selected) return;
        if (!authService.isLoggedIn()) {
            toast.error('Vui lòng đăng nhập để ứng tuyển.');
            window.location.href = '/login?redirect=/internships';
            return;
        }
        try {
            setApplying(true);
            const result = await internshipService.applyInternship(selected.id, coverLetter);
            setAppliedResult(result);
            toast.success('Đã gửi hồ sơ ứng tuyển.');
        }
        catch (error: any) {
            toast.error(error.message || 'Ứng tuyển thất bại.');
        }
        finally {
            setApplying(false);
        }
    };
    useEffect(() => {
        fetchInternships(1);
    }, []);
    const fetchInternships = async (pageNum: number) => {
        try {
            setLoading(true);
            const data: any = await internshipService.getInternships(pageNum, 50);
            const payload = data.data ?? data;
            const items = payload.items || (Array.isArray(payload) ? payload : []) || [];
            setInternships(items);
        }
        catch (error: any) {
            toast.error(error.message || 'Không thể tải danh sách thực tập');
        }
        finally {
            setLoading(false);
        }
    };
    const filteredInternships = internships.filter(job => (job.title || '').toLowerCase().includes(searchTerm.toLowerCase()) ||
        (job.company?.full_name || '').toLowerCase().includes(searchTerm.toLowerCase()) ||
        (job.location || '').toLowerCase().includes(searchTerm.toLowerCase()));
    const paginatedInternships = filteredInternships.slice((currentPage - 1) * pageSize, currentPage * pageSize);
    return (<ContentShell>
      <HubTabBar hubId="career"/>
      <SectionHeader title="Cơ hội Thực tập" subtitle="Tìm kiếm các vị trí thực tập tốt nhất từ các đối tác doanh nghiệp của EduMap." icon={Briefcase} right={<span className="text-xs text-muted-foreground">{filteredInternships.length} vị trí khả dụng</span>}/>

      <SearchInput value={searchTerm} onChange={(val) => {
            setSearchTerm(val);
            setCurrentPage(1);
        }} placeholder="Tìm tên công ty, vị trí, địa điểm..."/>

      {loading ? (<div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-4">
          {Array.from({ length: 8 }).map((_, i) => (<Card key={i} className="h-64 rounded-2xl">
              <CardContent className="p-0 h-full"><Skeleton className="h-full w-full rounded-2xl"/></CardContent>
            </Card>))}
        </div>) : filteredInternships.length > 0 ? (<>
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-4">
            {paginatedInternships.map(job => (<div key={job.id} role="button" tabIndex={0} onClick={() => openInternship(job)} onKeyDown={(e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); openInternship(job); } }} className="block w-full group h-full cursor-pointer text-left focus:outline-none focus-visible:ring-2 focus-visible:ring-ring/30 rounded-2xl">
                <div className="h-full rounded-2xl border border-border/80 bg-card p-4 sm:p-5 shadow-sm hover:shadow-md transition-all hover:border-foreground/20 flex flex-col justify-between relative">
                  <div className="absolute top-3.5 right-3.5 z-10">
                    <BookmarkButton targetType="internships" targetId={job.id} size="sm"/>
                  </div>

                  <div>
                    <div className="flex items-center gap-3 mb-3 pr-8">
                      <div className="flex h-11 w-11 shrink-0 items-center justify-center overflow-hidden rounded-xl border border-border bg-secondary/80">
                        <MediaImage src={job.company?.avatar_url} alt={job.company?.full_name || "Nhà tuyển dụng"} kind="avatar" glyph="🏢"/>
                      </div>
                      <div className="min-w-0 flex-1">
                        <span className={`inline-block px-2 py-0.5 rounded-full text-[10px] font-bold ${job.status === 'open'
                    ? 'bg-accent/15 text-accent border border-accent/20'
                    : 'bg-destructive/15 text-destructive border border-destructive/20'}`}>
                          {job.status === 'open' ? 'ĐANG MỞ' : 'ĐÃ ĐÓNG'}
                        </span>
                        <p className="text-xs font-medium text-muted-foreground truncate mt-0.5">
                          {job.company?.full_name || 'Doanh nghiệp đối tác'}
                        </p>
                      </div>
                    </div>

                    
                    <h3 className="text-base font-bold text-foreground group-hover:text-foreground/80 transition-colors line-clamp-2 min-h-[3rem] mb-2">
                      {job.title}
                    </h3>

                    
                    <div className="space-y-1.5 text-xs text-muted-foreground mb-4">
                      <div className="flex items-center gap-1.5 truncate">
                        <MapPin className="w-3.5 h-3.5 text-muted-foreground shrink-0"/>
                        <span className="truncate">{job.location || 'Đồng Nai'}</span>
                      </div>
                      <div className="flex items-center gap-1.5 font-semibold text-accent">
                        <DollarSign className="w-3.5 h-3.5 shrink-0"/>
                        <span>{job.salary_range || 'Thỏa thuận'}</span>
                      </div>
                      <div className="flex items-center gap-1.5">
                        <Clock className="w-3.5 h-3.5 text-muted-foreground shrink-0"/>
                        <span>Hạn: {new Date(job.created_at).toLocaleDateString('vi-VN')}</span>
                      </div>
                    </div>
                  </div>

                  
                  <div className="pt-3 border-t border-border/80 flex items-center justify-between">
                    <span className="rounded-md bg-secondary/80 px-2 py-0.5 text-[10px] font-medium text-foreground truncate max-w-[140px]">
                      {job.field || 'Thực tập'}
                    </span>
                    <span className="inline-flex items-center gap-1 text-xs font-bold text-foreground group-hover:text-foreground/70">
                      Chi tiết <ArrowUpRight className="w-3.5 h-3.5 transition-transform group-hover:translate-x-0.5 group-hover:-translate-y-0.5"/>
                    </span>
                  </div>
                </div>
              </div>))}
          </div>

          {filteredInternships.length > pageSize && (<div className="pt-6">
              <Pagination currentPage={currentPage} totalPages={Math.ceil(filteredInternships.length / pageSize)} onPageChange={setCurrentPage}/>
            </div>)}
        </>) : (<EmptyState title="Không tìm thấy cơ hội thực tập" description="Hãy thử thay đổi từ khóa tìm kiếm hoặc kiểm tra lại sau." icon={<Briefcase className="w-10 h-10 text-muted-foreground/30"/>}/>)}
      {selected && (<DetailPopup open={!!selected} onClose={() => setSelected(null)} title={selected.title} subtitle={<span className="inline-flex items-center gap-1.5"><Building2 className="h-3.5 w-3.5"/>{selected.company?.full_name || 'Doanh nghiệp đối tác'}</span>} maxWidth="2xl">
          <div className="space-y-5 text-sm">
            <div className="flex flex-wrap gap-2">
              <span className={`inline-flex items-center gap-1.5 rounded-full border px-2.5 py-1 text-[11px] font-bold ${selected.status === 'open' ? 'border-accent/30 bg-accent/15 text-accent' : 'border-destructive/30 bg-destructive/15 text-destructive'}`}>
                {selected.status === 'open' ? 'ĐANG MỞ ĐĂNG KÝ' : 'ĐÃ ĐÓNG ĐĂNG KÝ'}
              </span>
              <span className="inline-flex items-center gap-1.5 rounded-full border border-border bg-secondary px-2.5 py-1 text-[11px] font-semibold text-foreground/70">
                <MapPin className="h-3.5 w-3.5"/>{selected.location ? 'Xem trên bản đồ' : 'Chưa cập nhật địa chỉ'}
              </span>
              <span className="inline-flex items-center gap-1.5 rounded-full border border-border bg-secondary px-2.5 py-1 text-[11px] font-semibold text-foreground/70">
                <DollarSign className="h-3.5 w-3.5"/>{selected.salary_range || 'Thoả thuận'}
              </span>
              <span className="inline-flex items-center gap-1.5 rounded-full border border-border bg-secondary px-2.5 py-1 text-[11px] font-semibold text-foreground/70">
                <Briefcase className="h-3.5 w-3.5"/>{selected.field || 'Chưa phân loại'}
              </span>
            </div>

            <section className="space-y-2">
              <h3 className="text-sm font-bold text-foreground">Mô tả công việc</h3>
              <p className="whitespace-pre-wrap leading-relaxed text-foreground/70">{selected.description || 'Chưa có mô tả chi tiết.'}</p>
            </section>

            <div className="border-t border-border pt-4">
              {appliedResult ? (
                <div className="space-y-2 rounded-xl border border-success/30 bg-success/10 p-4 text-center">
                  <CheckCircle2 className="mx-auto h-6 w-6 text-success"/>
                  <p className="text-sm font-bold text-foreground">Đã nộp đơn thành công</p>
                  {appliedResult.tracking_id && (<p className="text-[11px] text-foreground/60">Mã theo dõi: <span className="font-mono font-bold text-foreground">{String(appliedResult.tracking_id).slice(0, 8).toUpperCase()}</span></p>)}
                  <p className="text-[11px] text-foreground/60">Nhà tuyển dụng sẽ liên hệ nếu hồ sơ phù hợp.</p>
                </div>
              ) : selected.status !== 'open' ? (
                <p className="rounded-xl border border-border bg-secondary px-3.5 py-3 text-center text-xs text-foreground/60">Cơ hội này đã đóng đăng ký.</p>
              ) : (
                <form onSubmit={handleApply} className="space-y-3">
                  <div>
                    <label htmlFor={`intern-cover-${selected.id}`} className="mb-1.5 block text-[11px] font-bold uppercase tracking-wide text-muted-foreground">Thư giới thiệu</label>
                    <textarea id={`intern-cover-${selected.id}`} rows={3} value={coverLetter} onChange={(e) => setCoverLetter(e.target.value)} placeholder="Giới thiệu ngắn gọn về bản thân..." disabled={applying}
                      className="w-full resize-none rounded-xl border border-border bg-card px-3.5 py-2.5 text-sm focus:border-primary focus:outline-none"/>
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
