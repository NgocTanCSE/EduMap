"use client";
import { HubTabBar } from "@/components/hubs/HubTabBar";
import React, { useEffect, useState } from 'react';
import { PlaneTakeoff, MapPin, Users, Loader2, ArrowRight, Navigation, Plus } from 'lucide-react';
import { Button } from '@/components/ui/button';
import ContentShell from '@/components/ui/ContentShell';
import SectionHeader from '@/components/ui/SectionHeader';
import SearchInput from '@/components/ui/SearchInput';
import EmptyState from '@/components/ui/EmptyState';
import { DetailPopup } from '@/components/ui/DetailPopup';
import { intlService, InternationalProgram, AlumniNetwork } from '../../src/services/intl.service';
import { authService } from '../../src/services/auth.service';
import { toast } from "@/src/lib/toast";
import { BookmarkButton } from '@/components/ui/BookmarkButton';
import Pagination from '@/components/ui/Pagination';
import { avatarFallback } from '@/src/lib/illustrations';
export default function IntlPage() {
    const [activeTab, setActiveTab] = useState<'programs' | 'alumni'>('programs');
    const [programs, setPrograms] = useState<InternationalProgram[]>([]);
    const [programsLoading, setProgramsLoading] = useState(false);
    const [programSearch, setProgramSearch] = useState('');
    const [programPage, setProgramPage] = useState(1);
    const programPageSize = 8;
    const [alumni, setAlumni] = useState<AlumniNetwork[]>([]);
    const [alumniLoading, setAlumniLoading] = useState(false);
    const [alumniSearch, setAlumniSearch] = useState('');
    const [alumniPage, setAlumniPage] = useState(1);
    const alumniPageSize = 8;
    const [showJoinModal, setShowJoinModal] = useState(false);
    const [selectedProgram, setSelectedProgram] = useState<InternationalProgram | null>(null);
    const [joinForm, setJoinForm] = useState({
        university: '',
        country: '',
        major: '',
        latitude: '',
        longitude: '',
        contact_email: '',
    });
    const [joining, setJoining] = useState(false);
    useEffect(() => {
        if (activeTab === 'programs') {
            fetchPrograms();
        }
        else {
            fetchAlumni();
        }
    }, [activeTab]);
    const fetchPrograms = async () => {
        try {
            setProgramsLoading(true);
            const data = await intlService.getPrograms();
            setPrograms(Array.isArray(data) ? data : []);
        }
        catch (error: any) {
            toast.error(error.message || 'Không thể tải danh sách chương trình');
        }
        finally {
            setProgramsLoading(false);
        }
    };
    const fetchAlumni = async () => {
        try {
            setAlumniLoading(true);
            const data = await intlService.getAlumni();
            setAlumni(Array.isArray(data) ? data : []);
        }
        catch (error: any) {
            toast.error(error.message || 'Không thể tải mạng lưới cựu sinh viên');
        }
        finally {
            setAlumniLoading(false);
        }
    };
    const handleJoinAlumni = async (e: React.FormEvent) => {
        e.preventDefault();
        if (!authService.isLoggedIn()) {
            toast.error('Vui lòng đăng nhập để tham gia mạng lưới');
            return;
        }
        const user = authService.getUser();
        if (!user)
            return;
        if (!joinForm.latitude || !joinForm.longitude) {
            toast.error('Vui lòng chọn hoặc nhập tọa độ vị trí của bạn');
            return;
        }
        try {
            setJoining(true);
            await intlService.registerAlumni({
                full_name: user.fullName,
                ...joinForm
            });
            toast.success('Đã tham gia mạng lưới lưu học sinh thành công!');
            setShowJoinModal(false);
            fetchAlumni();
        }
        catch (error: any) {
            toast.error(error.message);
        }
        finally {
            setJoining(false);
        }
    };
    const getUserLocation = () => {
        if (navigator.geolocation) {
            navigator.geolocation.getCurrentPosition((position) => {
                setJoinForm({
                    ...joinForm,
                    latitude: position.coords.latitude.toString(),
                    longitude: position.coords.longitude.toString()
                });
                toast.success('Đã lấy tọa độ vị trí hiện tại');
            }, () => {
                toast.error('Không thể lấy vị trí. Vui lòng nhập thủ công.');
            });
        }
        else {
            toast.error('Trình duyệt không hỗ trợ Geolocation');
        }
    };
    const filteredPrograms = programs.filter(p => (p.title || '').toLowerCase().includes(programSearch.toLowerCase()) ||
        (p.host_country || '').toLowerCase().includes(programSearch.toLowerCase()) ||
        (p.organization || '').toLowerCase().includes(programSearch.toLowerCase()));
    const paginatedPrograms = filteredPrograms.slice((programPage - 1) * programPageSize, programPage * programPageSize);
    const filteredAlumni = alumni.filter(a => (a.full_name || '').toLowerCase().includes(alumniSearch.toLowerCase()) ||
        (a.country || '').toLowerCase().includes(alumniSearch.toLowerCase()) ||
        (a.university || '').toLowerCase().includes(alumniSearch.toLowerCase()) ||
        (a.major || '').toLowerCase().includes(alumniSearch.toLowerCase()));
    const paginatedAlumni = filteredAlumni.slice((alumniPage - 1) * alumniPageSize, alumniPage * alumniPageSize);
    return (<ContentShell>
      <HubTabBar hubId="learn"/>
      <SectionHeader title="Du học & Trao đổi" subtitle="Chương trình trao đổi, học bổng quốc tế và mạng lưới lưu học sinh Việt Nam trên toàn cầu." icon={PlaneTakeoff}/>

      {showJoinModal && (<div className="fixed inset-0 z-modal flex items-center justify-center bg-black/80 backdrop-blur-sm p-4">
            <div className="bg-card border border-border rounded-2xl p-6 sm:p-8 max-w-md w-full relative shadow-xl">
                <button onClick={() => setShowJoinModal(false)} className="absolute top-5 right-5 text-muted-foreground/60 hover:text-foreground">✕</button>
                <h3 className="text-xl font-bold mb-1">Tham gia Mạng lưới</h3>
                <p className="text-xs text-muted-foreground/80 mb-5">Kết nối với cộng đồng du học sinh EduMap trên toàn cầu.</p>

                <form onSubmit={handleJoinAlumni} className="space-y-3.5">
                    <div>
                        <label className="block text-[11px] font-bold text-muted-foreground uppercase mb-1">Trường Đại học *</label>
                        <input type="text" required value={joinForm.university} onChange={e => setJoinForm({ ...joinForm, university: e.target.value })} className="w-full bg-background border border-border rounded-xl px-3.5 py-2.5 text-sm focus:border-primary outline-none" placeholder="VD: Harvard University"/>
                    </div>
                    <div>
                        <label className="block text-[11px] font-bold text-muted-foreground uppercase mb-1">Quốc gia *</label>
                        <input type="text" required value={joinForm.country} onChange={e => setJoinForm({ ...joinForm, country: e.target.value })} className="w-full bg-background border border-border rounded-xl px-3.5 py-2.5 text-sm focus:border-primary outline-none" placeholder="VD: Hoa Kỳ"/>
                    </div>
                    <div>
                        <label className="block text-[11px] font-bold text-muted-foreground uppercase mb-1">Chuyên ngành *</label>
                        <input type="text" required value={joinForm.major} onChange={e => setJoinForm({ ...joinForm, major: e.target.value })} className="w-full bg-background border border-border rounded-xl px-3.5 py-2.5 text-sm focus:border-primary outline-none" placeholder="VD: Computer Science"/>
                    </div>
                    <div className="grid grid-cols-2 gap-3">
                        <div>
                            <label className="block text-[11px] font-bold text-muted-foreground uppercase mb-1">Vĩ độ (Lat) *</label>
                            <input type="number" step="any" required value={joinForm.latitude} onChange={e => setJoinForm({ ...joinForm, latitude: e.target.value })} className="w-full bg-background border border-border rounded-xl px-3.5 py-2.5 text-sm focus:border-primary outline-none"/>
                        </div>
                        <div>
                            <label className="block text-[11px] font-bold text-muted-foreground uppercase mb-1">Kinh độ (Lng) *</label>
                            <input type="number" step="any" required value={joinForm.longitude} onChange={e => setJoinForm({ ...joinForm, longitude: e.target.value })} className="w-full bg-background border border-border rounded-xl px-3.5 py-2.5 text-sm focus:border-primary outline-none"/>
                        </div>
                    </div>
                    <button type="button" onClick={getUserLocation} className="w-full py-2 bg-secondary text-foreground/70 rounded-xl text-xs font-semibold flex items-center justify-center gap-1.5 hover:bg-muted transition-colors">
                        <Navigation className="w-3.5 h-3.5"/> Tự động lấy vị trí hiện tại
                    </button>
                    <div>
                        <label className="block text-[11px] font-bold text-muted-foreground uppercase mb-1">Email Liên hệ *</label>
                        <input type="email" required value={joinForm.contact_email} onChange={e => setJoinForm({ ...joinForm, contact_email: e.target.value })} className="w-full bg-background border border-border rounded-xl px-3.5 py-2.5 text-sm focus:border-primary outline-none" placeholder="Email của bạn để kết nối"/>
                    </div>
                    <button type="submit" disabled={joining} className="w-full py-3 mt-3 rounded-xl bg-primary hover:bg-primary/90 text-primary-foreground text-sm font-bold transition-all disabled:opacity-50 flex justify-center items-center gap-2">
                        {joining ? <Loader2 className="w-4 h-4 animate-spin"/> : null} ĐĂNG KÝ VÀO BẢN ĐỒ
                    </button>
                </form>
            </div>
        </div>)}

      <div role="tablist" aria-label="Nội dung du học" className="flex flex-wrap gap-2">
        <button role="tab" aria-selected={activeTab === 'programs'} onClick={() => setActiveTab('programs')} className={`inline-flex items-center gap-2 rounded-xl px-4 py-2 text-xs font-bold uppercase tracking-wide transition-colors ${activeTab === 'programs' ? 'bg-primary text-primary-foreground' : 'border border-border bg-card text-foreground/70 hover:bg-muted'}`}>
          <PlaneTakeoff className="w-4 h-4"/> Chương trình quốc tế
        </button>
        <button role="tab" aria-selected={activeTab === 'alumni'} onClick={() => setActiveTab('alumni')} className={`inline-flex items-center gap-2 rounded-xl px-4 py-2 text-xs font-bold uppercase tracking-wide transition-colors ${activeTab === 'alumni' ? 'bg-primary text-primary-foreground' : 'border border-border bg-card text-foreground/70 hover:bg-muted'}`}>
          <Users className="w-4 h-4"/> Mạng lưới lưu học sinh
        </button>
      </div>

      
        {activeTab === 'programs' && (<div className="space-y-6 animate-in fade-in duration-300">
                <SearchInput value={programSearch} onChange={(value) => {
            setProgramSearch(value);
            setProgramPage(1);
        }} placeholder="Tìm tên, quốc gia, đơn vị..."/>

                {programsLoading ? (<div className="flex justify-center py-16"><Loader2 className="w-8 h-8 text-muted-foreground animate-spin"/></div>) : filteredPrograms.length > 0 ? (<>
                        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-4">
                            {paginatedPrograms.map(program => (<div key={program.id} className="rounded-2xl border border-border/80 bg-card p-5 shadow-sm hover:shadow-md transition-all hover:border-foreground/20 flex flex-col justify-between group relative">
                                    <div className="absolute top-3 right-3 z-10">
                                      <BookmarkButton targetType="intl_program" targetId={program.id} size="sm"/>
                                    </div>
                                    <div>
                                        <div className="flex items-center gap-2 mb-2.5 pr-8">
                                            <span className="px-2 py-0.5 bg-secondary rounded-full text-[10px] font-bold uppercase tracking-wider text-foreground/70 border border-border">
                                                {program.type || 'Học bổng'}
                                            </span>
                                            {program.application_deadline && (<span className="text-[11px] text-muted-foreground truncate">
                                                    Hạn: {new Date(program.application_deadline).toLocaleDateString('vi-VN')}
                                                </span>)}
                                        </div>
                                        <h3 onClick={() => setSelectedProgram(program)} className="text-base font-bold text-foreground mb-1.5 group-hover:text-foreground/70 transition-colors line-clamp-2 min-h-[3rem] cursor-pointer">
                                            {program.title}
                                        </h3>
                                        <div className="flex items-center gap-1.5 text-xs text-muted-foreground mb-3 truncate">
                                            <MapPin className="w-3.5 h-3.5 text-muted-foreground shrink-0"/>
                                            <span className="truncate">{program.host_country} • {program.organization}</span>
                                        </div>
                                        <p className="text-xs text-muted-foreground line-clamp-2 mb-4 leading-relaxed">
                                            {program.description}
                                        </p>
                                    </div>

                                    <div>
                                        <div className="flex gap-1.5 mb-4 flex-wrap">
                                            {program.benefits?.slice(0, 2).map((b, i) => (<span key={i} className="px-2 py-0.5 bg-secondary text-foreground/70 text-[10px] font-medium rounded border border-border line-clamp-1 max-w-[180px]">
                                                    {b}
                                                </span>))}
                                            {program.benefits && program.benefits.length > 2 && (<span className="px-1.5 py-0.5 bg-muted text-muted-foreground text-[10px] rounded">
                                                    +{program.benefits.length - 2}
                                                </span>)}
                                        </div>
                                        {program.apply_url ? (<a href={program.apply_url} target="_blank" rel="noopener noreferrer" className="inline-flex items-center justify-center w-full py-2 rounded-xl bg-secondary hover:bg-muted text-foreground/70 hover:text-foreground border border-border text-xs font-bold transition-all gap-1.5">
                                                Ứng tuyển ngay <ArrowRight className="w-3.5 h-3.5"/>
                                            </a>) : (<div className="text-center text-xs text-muted-foreground py-2">
                                                Liên hệ qua EduMap
                                            </div>)}
                                    </div>
                                </div>))}
                        </div>
                        {filteredPrograms.length > programPageSize && (<div className="pt-6">
                                <Pagination currentPage={programPage} totalPages={Math.ceil(filteredPrograms.length / programPageSize)} onPageChange={setProgramPage}/>
                            </div>)}
                    </>) : (<EmptyState title="Không tìm thấy chương trình quốc tế phù hợp" description="Thử điều chỉnh từ khoá tìm kiếm của bạn."/>)}
            </div>)}

        {activeTab === 'alumni' && (<div className="space-y-6 animate-in fade-in duration-300">
                <div className="flex flex-col gap-3 sm:flex-row sm:items-center">
                  <div className="flex-1"><SearchInput value={alumniSearch} onChange={(value) => {
            setAlumniSearch(value);
            setAlumniPage(1);
        }} placeholder="Tìm theo tên, trường, ngành..."/></div>
                  <Button onClick={() => setShowJoinModal(true)} className="shrink-0 rounded-xl px-4 py-2 text-xs font-bold">
                    <Plus className="mr-1.5 h-3.5 w-3.5"/> Thêm vị trí
                  </Button>
                </div>

                {alumniLoading ? (<div className="flex justify-center py-16"><Loader2 className="w-8 h-8 text-muted-foreground animate-spin"/></div>) : filteredAlumni.length > 0 ? (<>
                        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4 gap-4">
                            {paginatedAlumni.map(person => (<div key={person.id} className="rounded-2xl border border-border/80 bg-card p-4 sm:p-5 shadow-sm hover:shadow-md transition-all hover:border-foreground/20 flex flex-col justify-between relative">
                                    <div className="absolute top-3 right-3 z-10">
                                      <BookmarkButton targetType="intl_alumni" targetId={person.id} size="sm"/>
                                    </div>
                                    <div>
                                        <div className="flex items-center gap-3 mb-3 pr-8">
                                            <img src={avatarFallback(person.full_name)} alt="" className="w-11 h-11 rounded-full border border-border object-cover"/>
                                            <div className="min-w-0 flex-1">
                                                <h3 className="font-bold text-sm text-foreground truncate">{person.full_name}</h3>
                                                <p className="text-xs text-foreground/70 font-medium flex items-center gap-1 truncate">
                                                    <MapPin className="w-3 h-3 shrink-0"/> {person.country}
                                                </p>
                                            </div>
                                        </div>
                                        <div className="space-y-1 text-xs text-muted-foreground mb-4 bg-muted/40 p-2.5 rounded-xl border border-border/50">
                                            <p className="truncate"><strong className="text-foreground/80 font-medium">Trường:</strong> {person.university}</p>
                                            <p className="truncate"><strong className="text-foreground/80 font-medium">Ngành:</strong> {person.major}</p>
                                        </div>
                                    </div>
                                    <a href={`mailto:${person.contact_email}`} className="w-full py-2 text-center rounded-xl bg-card border border-border hover:bg-secondary hover:text-foreground hover:border-border text-xs font-bold transition-all">
                                        Liên hệ giao lưu
                                    </a>
                                </div>))}
                        </div>
                        {filteredAlumni.length > alumniPageSize && (<div className="pt-6">
                                <Pagination currentPage={alumniPage} totalPages={Math.ceil(filteredAlumni.length / alumniPageSize)} onPageChange={setAlumniPage}/>
                            </div>)}
                    </>) : (<EmptyState title="Mạng lưới lưu học sinh đang trống" description="Chưa có cựu sinh viên nào phù hợp với tìm kiếm của bạn." action={{ label: "Thêm vị trí của bạn", onClick: () => setShowJoinModal(true) }}/>)}
            </div>)}

      {selectedProgram && (<DetailPopup open={!!selectedProgram} onClose={() => setSelectedProgram(null)} title={selectedProgram.title} subtitle={selectedProgram.organization || 'Chương trình quốc tế'} maxWidth="2xl">
          <div className="space-y-4 text-sm">
            <div className="flex flex-wrap gap-2">
              {selectedProgram.type && (<span className="inline-flex items-center gap-1.5 rounded-full border border-border bg-secondary px-2.5 py-1 text-[11px] font-semibold text-foreground/70">{selectedProgram.type}</span>)}
              {selectedProgram.host_country && (<span className="inline-flex items-center gap-1.5 rounded-full border border-border bg-secondary px-2.5 py-1 text-[11px] font-semibold text-foreground/70"><MapPin className="h-3.5 w-3.5"/>{selectedProgram.host_country}</span>)}
              {selectedProgram.application_deadline && (<span className="inline-flex items-center gap-1.5 rounded-full border border-border bg-secondary px-2.5 py-1 text-[11px] font-semibold text-foreground/70">Hạn: {new Date(selectedProgram.application_deadline).toLocaleDateString('vi-VN')}</span>)}
            </div>
            {selectedProgram.description && (<p className="whitespace-pre-wrap leading-relaxed text-foreground/70">{selectedProgram.description}</p>)}
            {selectedProgram.benefits && selectedProgram.benefits.length > 0 && (
              <section className="space-y-2">
                <h3 className="text-sm font-bold text-foreground">Quyền lợi</h3>
                <ul className="space-y-1.5 text-xs text-foreground/70">
                  {selectedProgram.benefits.map((b, i) => (<li key={i} className="flex items-start gap-2"><span className="mt-1 h-1.5 w-1.5 shrink-0 rounded-full bg-primary/60"/>{b}</li>))}
                </ul>
              </section>
            )}
            {selectedProgram.apply_url && (
              <a href={selectedProgram.apply_url} target="_blank" rel="noopener noreferrer" className="inline-flex w-full items-center justify-center gap-1.5 rounded-xl bg-primary py-3 text-sm font-bold text-primary-foreground transition-colors hover:bg-primary/90">
                Ứng tuyển ngay <ArrowRight className="h-4 w-4"/>
              </a>
            )}
          </div>
        </DetailPopup>)}
    </ContentShell>);
}
