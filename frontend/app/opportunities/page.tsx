"use client";
import React, { useEffect, useMemo, useState } from 'react';
import { Target, Search, MapPin, Calendar, Users, ArrowRight, Loader2, Compass } from 'lucide-react';
import { opportunityService, Opportunity } from '../../src/services/opportunity.service';
import { toast } from "@/src/lib/toast";
import Thumb from '@/components/ui/Thumb';
import { Input } from '@/components/ui/input';
 '@/components/ui/button';
import { opportunityIllustration } from '@/src/lib/illustrations';
import { BookmarkButton } from '@/components/ui/BookmarkButton';
import { DetailPopup } from '@/components/ui/DetailPopup';
import { HubTabBar } from '@/components/hubs/HubTabBar';
import { opportunityTypeLabel } from "@/src/lib/labels";
export default function OpportunitiesPage() {
    const [opportunities, setOpportunities] = useState<Opportunity[]>([]);
    const [loading, setLoading] = useState(true);
    const [searchTerm, setSearchTerm] = useState('');
    const [activeCategory, setActiveCategory] = useState<string>('');
    const [selectedOpp, setSelectedOpp] = useState<Opportunity | null>(null);
    useEffect(() => {
        fetchOpportunities();
    }, [activeCategory]);
    const fetchOpportunities = async () => {
        try {
            setLoading(true);
            const data = await opportunityService.getOpportunities(activeCategory || undefined);
            setOpportunities((data as any).data || (Array.isArray(data) ? data : []) || []);
        }
        catch (error: any) {
            toast.error('Không thể tải danh sách cơ hội');
        }
        finally {
            setLoading(false);
        }
    };
    // `description` là nullable (opt_text ở backend) — `.toLowerCase()` trên null
    // làm cả trang Cơ hội trắng khi một dòng không có mô tả.
    const filteredData = useMemo(() => {
        const needle = searchTerm.trim().toLowerCase();
        if (!needle)
            return opportunities;
        return opportunities.filter((opp) => `${opp.title || ""} ${opp.description || ""} ${opp.organization || ""}`
            .toLowerCase()
            .includes(needle));
    }, [opportunities, searchTerm]);
    return (<div className="min-h-dvh bg-background text-foreground">
      <HubTabBar hubId="career" />
      <div className="page-shell">
      <div className="text-center space-y-6 max-w-3xl mx-auto">
          <div className="inline-flex items-center gap-2 px-4 py-2 rounded-full bg-secondary border border-border text-foreground/70 text-xs font-bold uppercase tracking-widest">
              <Compass className="w-4 h-4"/> Bản đồ Cơ hội
          </div>
          <h1 className="h1-page">Mở Rộng Giới Hạn</h1>
          <p className="text-muted-foreground/60 leading-relaxed">
              Khám phá các khóa học miễn phí, cuộc thi, hoạt động ngoại khóa và tìm kiếm đồng đội để cùng nhau chinh phục thử thách.
          </p>
      </div>

      <div className="flex flex-col md:flex-row justify-between items-center gap-4 bg-card border border-border p-4 rounded-xl">
          <div className="flex overflow-x-auto w-full md:w-auto gap-2 pb-2 md:pb-0 scrollbar-hide">
              {/* Truyền **mã** DB (`competition`) chứ không phải nhãn tiếng Việt: trước
                  đây filter gửi "Cuộc thi" và backend so `type = 'Cuộc thi'` → 0 dòng. */}
              {[{ value: '', label: 'Tất cả' }, { value: 'competition', label: 'Cuộc thi' }, { value: 'course', label: 'Khóa học' }, { value: 'event', label: 'Hoạt động' }].map((tab) => (<button key={tab.value} onClick={() => setActiveCategory(tab.value)} aria-pressed={activeCategory === tab.value} className={`px-6 py-2 rounded-xl text-sm font-bold whitespace-nowrap transition-all ${activeCategory === tab.value ? 'bg-primary text-primary-foreground' : 'bg-card text-muted-foreground/70 hover:text-foreground hover:bg-muted border border-border'}`}>
                      {tab.label}
                  </button>))}
          </div>

          <div className="relative w-full md:w-80">
              <Input type="text" value={searchTerm} onChange={(e) => setSearchTerm(e.target.value)} placeholder="Tìm kiếm..." icon={Search} className="form-input input-with-icon"/>
          </div>
      </div>

      
      {loading ? (<div className="flex justify-center py-12"><Loader2 className="w-10 h-10 text-muted-foreground animate-spin"/></div>) : filteredData.length > 0 ? (<div className="card-grid">
              {filteredData.map(opp => (<div key={opp.id} className="card-surface card-equal group flex flex-col relative">
                      <BookmarkButton targetType="opportunity" targetId={opp.id} size="sm" className="absolute top-3 right-3 z-10"/>
                      <div className="-mx-6 -mt-6 mb-5 overflow-hidden rounded-t-xl border-b border-border">
                          <Thumb src={opportunityIllustration(opp.category, opp.title)} alt={opp.title} aspect="16/7" className="rounded-none"/>
                      </div>
                      <div className="flex justify-between items-start mb-4">
                          <span className="px-3 py-1 bg-card border border-border rounded-full text-[10px] font-bold uppercase tracking-widest text-foreground/70">
                              {opportunityTypeLabel(opp.category)}
                          </span>
                          {opp.is_team_finding_open && (<span className="flex items-center gap-1 text-[10px] font-bold text-foreground/70 bg-secondary px-2 py-1 rounded-lg border border-border">
                                  <Users className="w-3 h-3"/> TÌM ĐỒNG ĐỘI
                              </span>)}
                      </div>

                      <h3 className="h3-card mb-3 group-hover:text-foreground/70 transition-colors line-clamp-2">
                          {opp.title}
                      </h3>

                      <p className="text-sm text-muted-foreground/60 line-clamp-3 mb-6 flex-1">
                          {opp.description}
                      </p>

                      <div className="space-y-3 pt-4 border-t border-border mb-6">
                          <div className="flex items-center gap-2 text-xs text-muted-foreground/60">
                              <MapPin className="w-4 h-4 text-muted-foreground"/>
                              <span className="truncate">{opp.address || 'Trực tuyến'}</span>
                          </div>
                          <div className="flex items-center gap-2 text-xs text-muted-foreground/60">
                              <Calendar className="w-4 h-4 text-muted-foreground"/>
                              {opp.deadline ? `Hạn chót: ${new Date(opp.deadline).toLocaleDateString('vi-VN')}` : 'Không có hạn chót'}
                          </div>
                      </div>

                      <div className="flex flex-wrap gap-2 mb-6">
                          {opp.tags?.slice(0, 3).map((tag, i) => (<span key={i} className="text-[10px] bg-card/20 text-muted-foreground/60 px-2 py-1 rounded border border-border">#{tag}</span>))}
                      </div>

                      <button onClick={() => setSelectedOpp(opp)} className="card-footer group-hover:bg-secondary group-hover:border-border group-hover:text-foreground transition-all text-sm font-bold w-full text-left cursor-pointer">
                          <span className="flex items-center gap-2">XEM CHI TIẾT <ArrowRight className="w-4 h-4"/></span>
                      </button>
                  </div>))}
          </div>) : (<div className="text-center py-12 bg-card border border-dashed border-border rounded-xl">
              <Target className="w-12 h-12 text-muted-foreground/10 mx-auto mb-4"/>
              <p className="text-muted-foreground/60">Không tìm thấy cơ hội nào phù hợp.</p>
          </div>)}

      
      {selectedOpp && (<DetailPopup open={!!selectedOpp} onClose={() => setSelectedOpp(null)} title={selectedOpp.title} subtitle={opportunityTypeLabel(selectedOpp.category)} maxWidth="2xl">
          <div className="space-y-4 text-sm">
            <p className="text-foreground/80 leading-relaxed">
              {selectedOpp.description}
            </p>
            <div className="space-y-2 text-xs">
              <div className="flex items-center gap-2">
                <MapPin className="w-4 h-4 text-muted-foreground"/>
                <span className="font-medium">Địa chỉ:</span>
                <span>{selectedOpp.address || "Trực tuyến"}</span>
              </div>
              <div className="flex items-center gap-2">
                <Calendar className="w-4 h-4 text-accent"/>
                <span className="font-medium">Hạn chót:</span>
                <span>
                  {selectedOpp.deadline
                ? new Date(selectedOpp.deadline).toLocaleDateString("vi-VN")
                : "Không có hạn chót"}
                </span>
              </div>
              {selectedOpp.is_team_finding_open && (<div className="flex items-center gap-2">
                  <Users className="w-4 h-4 text-muted-foreground"/>
                  <span className="font-medium">Tìm đồng đội:</span>
                  <span className="text-foreground font-bold">Đang mở</span>
                </div>)}
              {selectedOpp.tags && selectedOpp.tags.length > 0 && (<div className="flex flex-wrap gap-1 mt-2">
                  {selectedOpp.tags.map((tag, i) => (<span key={i} className="px-3 py-1 bg-card border border-border rounded-lg text-xs text-muted-foreground/70">#{tag}</span>))}
                </div>)}
              {selectedOpp.url && (<div className="pt-2 border-t border-border">
                  <a href={selectedOpp.url} target="_blank" rel="noopener noreferrer" className="text-foreground/70 hover:text-foreground hover:underline inline-flex items-center gap-1 text-xs font-medium">
                    Nguồn chính thức ↗
                  </a>
                </div>)}
            </div>
          </div>
        </DetailPopup>)}

    </div>
    </div>);
}
