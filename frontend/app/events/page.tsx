"use client";
import { HubTabBar } from "@/components/hubs/HubTabBar";
import React, { useEffect, useMemo, useState } from 'react';
import { Calendar, MapPin, Users, ArrowRight, Plus, ExternalLink } from 'lucide-react';
import { eventsService, Event } from '../../src/services/events.service';
import { toast } from "@/src/lib/toast";
import ContentShell from '@/components/ui/ContentShell';
import SectionHeader from '@/components/ui/SectionHeader';
import SearchInput from '@/components/ui/SearchInput';
import Thumb from '@/components/ui/Thumb';
import { BookmarkButton } from '@/components/ui/BookmarkButton';
import Pagination from '@/components/ui/Pagination';
import { Card, CardHeader, CardTitle, CardContent } from '@/components/ui/card';
import Skeleton from '@/components/ui/skeleton';
import EmptyState from '@/components/ui/EmptyState';
import { DetailPopup } from '@/components/ui/DetailPopup';
import { eventIllustration } from '@/src/lib/illustrations';
import { daysUntilLabel, descriptionBody } from "@/src/lib/description";
export default function EventsListPage() {
    const [events, setEvents] = useState<Event[]>([]);
    const [loading, setLoading] = useState(true);
    const [searchTerm, setSearchTerm] = useState('');
    const [selectedEvent, setSelectedEvent] = useState<Event | null>(null);
    const [page, setPage] = useState(1);
    const pageSize = 6;
    useEffect(() => {
        fetchEvents();
    }, []);
    const fetchEvents = async () => {
        try {
            setLoading(true);
            const data = await eventsService.getAllEvents();
            setEvents((data as any).data || (Array.isArray(data) ? data : []) || []);
        }
        catch (error: any) {
            toast.error(error.message || 'Không thể tải danh sách sự kiện');
        }
        finally {
            setLoading(false);
        }
    };
    const filteredEvents = useMemo(() => {
        const needle = searchTerm.trim().toLowerCase();
        if (!needle)
            return events;
        return events.filter((event) => `${event.title} ${event.location || ""} ${event.type || ""}`.toLowerCase().includes(needle));
    }, [events, searchTerm]);
    // Đổi từ khoá khi đang ở trang cuối → trang đó không còn tồn tại.
    useEffect(() => {
        setPage(1);
    }, [searchTerm]);
    const totalPages = Math.max(1, Math.ceil(filteredEvents.length / pageSize));
    return (<ContentShell>
      <HubTabBar hubId="community"/>
      <SectionHeader title="Workshop & Sự kiện" subtitle="Nâng cao kiến thức và kết nối cùng cộng đồng EduMap." icon={Calendar} right={<a href="/events/create" className="inline-flex items-center gap-2 rounded-full bg-primary px-4 py-2 text-xs font-bold text-primary-foreground transition-colors hover:bg-primary/85">
            <Plus className="h-4 w-4"/> Tạo sự kiện
          </a>}/>

      <SearchInput value={searchTerm} onChange={setSearchTerm} placeholder="Tìm kiếm sự kiện, địa điểm..."/>

      {loading ? (<div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-6">
          {Array.from({ length: 6 }).map((_, i) => (<Card key={i} className="h-64">
              <CardContent className="p-0"><Skeleton className="h-full w-full"/></CardContent>
            </Card>))}
        </div>) : filteredEvents.length > 0 ? (<div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-6">
          {filteredEvents.slice((page - 1) * pageSize, page * pageSize).map(event => {
                const capacity = Math.max(1, Number(event.capacity) || 100);
                const progress = Math.min(100, Math.round(((Number(event.registered_count) || 0) / capacity) * 100));
                const startDate = new Date(event.start_date);
                // Nhãn tính từ ngày thật: backend mặc định `status = 'upcoming'`, nên
                // điều kiện `=== 'active'` cũ gắn "ĐÃ KẾT THÚC" cho mọi sự kiện sắp tới.
                const badge = (daysUntilLabel(event.start_date) || 'SẮP DIỄN RA').toUpperCase();
                return (<button key={event.id} onClick={() => setSelectedEvent(event)} className="group text-left w-full">
                <Card className="flex flex-col h-full">
                  <div className="relative">
                    <Thumb src={event.image_url} fallbackSrc={eventIllustration(event.type, event.title)} alt={event.title} aspect="16/10"/>
                    <span className="absolute top-3 left-3 px-2.5 py-0.5 rounded-full text-[10px] font-bold bg-foreground/10 text-foreground">
                      {badge}
                    </span>
                    <BookmarkButton targetType="event" targetId={event.id} size="sm" className="absolute top-3 right-3 z-10"/>
                  </div>
                  <CardHeader>
                    <CardTitle className="min-h-[2.75rem] text-base line-clamp-2 group-hover:text-foreground/70 transition-colors">
                      {event.title}
                    </CardTitle>
                  </CardHeader>
                  <CardContent className="flex flex-1 flex-col space-y-2 text-sm text-foreground/60">
                    <div className="flex items-center gap-2">
                      <Calendar className="w-4 h-4 text-muted-foreground"/>
                      {startDate.toLocaleDateString('vi-VN')} ·{' '}
                      {startDate.toLocaleTimeString('vi-VN', { hour: '2-digit', minute: '2-digit' })}
                    </div>
                    <div className="flex items-center gap-2">
                      <MapPin className="w-4 h-4 text-muted-foreground"/>
                      <span className="line-clamp-1">{event.location}</span>
                    </div>
                    <div className="flex items-center gap-2">
                      <Users className="w-4 h-4 text-muted-foreground"/>
                      {event.registered_count}/{capacity} người tham gia
                    </div>

                    <div className="flex justify-between text-xs font-medium pt-2">
                      <span className={progress >= 90 ? 'text-destructive' : 'text-foreground/60'}>
                        {progress}%
                      </span>
                      <span className="text-foreground/40">chỗ trống</span>
                    </div>
                    <div className="h-1.5 w-full bg-foreground/10 rounded-full overflow-hidden">
                      <div className={`h-full transition-all ${progress >= 90 ? 'bg-destructive' : 'bg-primary'}`} style={{ width: `${progress}%` }}/>
                    </div>

                    <div className="mt-auto flex items-center justify-between pt-2 text-xs font-medium text-foreground/70">
                      CHI TIẾT <ArrowRight className="w-3 h-3"/>
                    </div>
                  </CardContent>
                </Card>
              </button>);
            })}
        </div>) : (<EmptyState title="Không tìm thấy sự kiện nào" description="Thử điều chỉnh từ khóa tìm kiếm của bạn."/>)}
      {!loading && filteredEvents.length > 0 && (<Pagination currentPage={page} totalPages={totalPages} onPageChange={setPage} totalItems={filteredEvents.length} pageSize={pageSize}/>)}

      
      {selectedEvent && (<DetailPopup open={!!selectedEvent} onClose={() => setSelectedEvent(null)} title={selectedEvent.title} subtitle={selectedEvent.location} maxWidth="2xl">
          <div className="space-y-4 text-sm">
            <Thumb src={selectedEvent.image_url} fallbackSrc={eventIllustration(selectedEvent.type, selectedEvent.title)} alt={selectedEvent.title} aspect="16/10" className="rounded-lg"/>
            <div className="space-y-2 text-xs">
              <div className="flex items-center gap-2">
                <Calendar className="w-4 h-4 text-muted-foreground"/>
                <span className="font-medium">Thời gian:</span>
                <span>
                  {new Date(selectedEvent.start_date).toLocaleDateString("vi-VN")}{" "}
                  (
                  {new Date(selectedEvent.start_date).toLocaleTimeString("vi-VN", {
                hour: "2-digit",
                minute: "2-digit",
            })}
                  )
                </span>
              </div>
              <div className="flex items-center gap-2">
                <MapPin className="w-4 h-4 text-accent"/>
                <span className="font-medium">Địa chỉ:</span>
                <span>{selectedEvent.location || "Chưa cập nhật"}</span>
              </div>
              <div className="flex items-center gap-2">
                <Users className="w-4 h-4 text-muted-foreground"/>
                <span className="font-medium">Sức chứa:</span>
                <span>
                  {(Number(selectedEvent.registered_count) || 0)}/
                  {Math.max(1, Number(selectedEvent.capacity) || 100)} người
                </span>
              </div>
            </div>
            {daysUntilLabel(selectedEvent.start_date) && (<p className="text-xs font-semibold text-primary">
                {daysUntilLabel(selectedEvent.start_date)}
              </p>)}
            {descriptionBody(selectedEvent.description) && (<p className="whitespace-pre-wrap text-sm leading-relaxed text-foreground/80">
                {descriptionBody(selectedEvent.description)}
              </p>)}
            {(selectedEvent as any).apply_url && (<div className="pt-2 border-t border-border">
                <a href={(selectedEvent as any).apply_url} target="_blank" rel="noopener noreferrer" className="text-foreground/70 hover:text-foreground hover:underline inline-flex items-center gap-1 text-xs font-medium">
                  Đăng ký sự kiện <ExternalLink className="w-3 h-3"/>
                </a>
              </div>)}
          </div>
        </DetailPopup>)}
    </ContentShell>);
}
