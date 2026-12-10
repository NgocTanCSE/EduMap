"use client";
import { HubTabBar } from "@/components/hubs/HubTabBar";
import React, { useEffect, useMemo, useState } from 'react';
import { Calendar, Trophy, ArrowRight } from 'lucide-react';
import { hackathonService, Hackathon } from '../../src/services/hackathon.service';
import { toast } from "@/src/lib/toast";
import ContentShell from '@/components/ui/ContentShell';
import SectionHeader from '@/components/ui/SectionHeader';
import SearchInput from '@/components/ui/SearchInput';
import { Card, CardHeader, CardTitle, CardContent } from '@/components/ui/card';
import Skeleton from '@/components/ui/skeleton';
import EmptyState from '@/components/ui/EmptyState';
import Pagination from '@/components/ui/Pagination';
import { DetailPopup } from '@/components/ui/DetailPopup';
import { Button } from '@/components/ui/button';
import { descriptionBody } from '@/src/lib/description';

export default function HackathonListPage() {
    const [hackathons, setHackathons] = useState<Hackathon[]>([]);
    const [loading, setLoading] = useState(true);
    const [searchTerm, setSearchTerm] = useState('');
    const [page, setPage] = useState(1);
    const pageSize = 6;
    const [selected, setSelected] = useState<Hackathon | null>(null);
    useEffect(() => {
        fetchHackathons();
    }, []);
    const fetchHackathons = async () => {
        try {
            setLoading(true);
            const data = await hackathonService.getHackathons();
            setHackathons((data as any).data || (Array.isArray(data) ? data : []) || []);
        }
        catch (error: any) {
            toast.error(error.message || 'Không thể tải danh sách Hackathon');
        }
        finally {
            setLoading(false);
        }
    };
    const filteredHackathons = useMemo(() => {
        const needle = searchTerm.trim().toLowerCase();
        if (!needle)
            return hackathons;
        return hackathons.filter((h) => `${h.title} ${h.description || ""}`.toLowerCase().includes(needle));
    }, [hackathons, searchTerm]);
    // Đổi từ khoá khi đang ở trang 3 mà kết quả chỉ còn 1 trang → bảng trắng.
    useEffect(() => {
        setPage(1);
    }, [searchTerm]);
    const totalPages = Math.max(1, Math.ceil(filteredHackathons.length / pageSize));
    return (<ContentShell>
      <HubTabBar hubId="community"/>
      <SectionHeader title="Sân chơi Hackathon" subtitle="Nơi hội tụ những ý tưởng đột phá và giải pháp công nghệ." icon={Trophy}/>

      <SearchInput value={searchTerm} onChange={setSearchTerm} placeholder="Tìm kiếm cuộc thi..."/>

      <div>
        <h3 className="text-lg font-semibold mb-3 flex items-center gap-2">
          <Trophy className="w-4 h-4 text-muted-foreground"/> Các cuộc thi đang diễn ra
        </h3>

        {loading ? (<div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
            {Array.from({ length: 6 }).map((_, i) => (<Card key={i} className="h-56">
                <CardContent className="p-0"><Skeleton className="h-full w-full"/></CardContent>
              </Card>))}
          </div>) : filteredHackathons.length > 0 ? (<div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
            {filteredHackathons.slice((page - 1) * pageSize, page * pageSize).map(hackathon => {
                const startDate = new Date(hackathon.start_date);
                const endDate = new Date(hackathon.end_date);
                return (<button type="button" onClick={() => setSelected(hackathon)} key={hackathon.id} className="group block w-full text-left">
                  <div className="flex flex-col h-full rounded-[22px] border border-border/80 bg-card shadow-orvel hover:shadow-pop transition-all duration-200 hover:-translate-y-0.5 hover:border-foreground/20 overflow-hidden">
                    <div className="h-1.5 w-full bg-primary/40 rounded-t-lg"/>
                    <CardHeader>
                      <span className={`px-2.5 py-0.5 text-[10px] font-bold uppercase rounded-full self-start ${hackathon.status === 'ongoing'
                        ? 'bg-success/15 text-success'
                        : hackathon.status === 'upcoming'
                            ? 'bg-secondary text-foreground/70'
                            : 'bg-foreground/5 text-foreground/40'}`}>
                        {hackathon.status === 'ongoing'
                        ? 'ĐANG DIỄN RA'
                        : hackathon.status === 'upcoming'
                            ? 'SẮP MỞ ĐĂNG KÝ'
                            : 'ĐÃ KẾT THÚC'}
                      </span>
                      <CardTitle className="mt-2 min-h-[2.75rem] text-base line-clamp-2 group-hover:text-foreground/70 transition-colors">
                        {hackathon.title}
                      </CardTitle>
                    </CardHeader>
                    <CardContent className="flex-1 flex flex-col gap-2 text-sm text-foreground/60">
                      <p className="line-clamp-2 flex-1">
                        {hackathon.description || 'Chưa có thông tin chi tiết.'}
                      </p>
                      <div className="flex items-center gap-2">
                        <Calendar className="w-4 h-4 text-muted-foreground"/>
                        {startDate.toLocaleDateString('vi-VN')} - {endDate.toLocaleDateString('vi-VN')}
                      </div>
                      <div className="mt-auto flex items-center justify-between pt-2 text-xs font-medium text-foreground/70">
                        XEM CHI TIẾT <ArrowRight className="w-3 h-3"/>
                      </div>
                    </CardContent>
                  </div>
                </button>);
            })}
          </div>) : (<EmptyState title="Chưa có cuộc thi nào" description="Các cuộc thi sẽ xuất hiện tại đây khi có cập nhật."/>)}
        {!loading && filteredHackathons.length > 0 && (<Pagination currentPage={page} totalPages={totalPages} onPageChange={setPage} totalItems={filteredHackathons.length} pageSize={pageSize}/>)}
      </div>

      {selected && (() => {
            const body = descriptionBody(selected.description);
            const start = new Date(selected.start_date);
            const end = new Date(selected.end_date);
            const statusLabel = selected.status === 'ongoing' ? 'ĐANG DIỄN RA' : selected.status === 'upcoming' ? 'SẮP MỞ ĐĂNG KÝ' : 'ĐÃ KẾT THÚC';
            return (<DetailPopup open={!!selected} onClose={() => setSelected(null)} title={selected.title} subtitle={<span className="inline-flex items-center gap-1.5"><Calendar className="h-3.5 w-3.5"/>{Number.isNaN(start.getTime()) ? 'Chưa xác định' : `${start.toLocaleDateString('vi-VN')} - ${end.toLocaleDateString('vi-VN')}`}</span>} maxWidth="2xl">
                <div className="space-y-4 text-sm">
                  <span className="inline-flex items-center gap-1.5 rounded-full border border-border bg-secondary px-2.5 py-1 text-[11px] font-bold text-foreground/70">{statusLabel}</span>
                  <p className="whitespace-pre-wrap leading-relaxed text-foreground/70">{body || 'Chưa có thông tin chi tiết.'}</p>
                  <div className="border-t border-border pt-4">
                    <Button onClick={() => { window.location.href = `/hackathon/${selected.id}`; }} className="w-full rounded-xl py-3 text-sm font-bold">Mở trang cuộc thi <ArrowRight className="ml-1.5 h-4 w-4"/></Button>
                  </div>
                </div>
              </DetailPopup>);
        })()}
    </ContentShell>);
}
