"use client";
import { useEscapeKey } from "@/src/hooks/useEscapeKey";
import { HubTabBar } from "@/components/hubs/HubTabBar";
import { useEffect, useState } from 'react';
import { Target, BrainCircuit, Sparkles, DollarSign, MapPin, Clock, TrendingUp, CheckCircle, AlertCircle, Loader2, Plus, X, RefreshCw, } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Card, CardHeader, CardTitle, CardContent } from '@/components/ui/card';
import ContentShell from '@/components/ui/ContentShell';
import SectionHeader from '@/components/ui/SectionHeader';
import EmptyState from '@/components/ui/EmptyState';
import { toast } from "@/src/lib/toast";
import { impactMatchService, SponsorNeed, SponsorProfile, MatchResult, RankMatchesResponse, NeedLifecycleStatus } from '../../src/services/impact-match.service';
import { BookmarkButton } from '@/components/ui/BookmarkButton';
import Pagination from '@/components/ui/Pagination';
const NEED_CATEGORIES = ['Tất cả', 'education_equipment', 'scholarship', 'infrastructure', 'environment', 'social_welfare'];

/** Vòng đời nhu cầu — mirrors Rust `update_need_status` (open|matched|funded|closed). */
const NEED_STATUS_LABELS: Record<string, string> = {
    open: 'Đang tìm nhà tài trợ',
    matched: 'Đã ghép — đang đàm phán',
    funded: 'Đã được tài trợ',
    closed: 'Đã đóng',
};
const NEED_STATUS_COLORS: Record<string, string> = {
    open: 'bg-info/15 text-info border-info/30',
    matched: 'bg-warning/15 text-warning border-warning/30',
    funded: 'bg-success/15 text-success border-success/30',
    closed: 'bg-muted/60 text-muted-foreground border-border',
};
const URGENCY_LABELS: Record<string, string> = {
    critical: 'Khẩn cấp',
    high: 'Cao',
    medium: 'Trung bình',
    low: 'Thấp',
};
const URGENCY_COLORS: Record<string, string> = {
    critical: 'bg-destructive/20 text-destructive border-destructive/30',
    high: 'bg-warning/20 text-warning border-warning/30',
    medium: 'bg-secondary text-foreground/70 border-border',
    low: 'bg-muted/40 text-foreground/60 border-border',
};
export default function ImpactMatchPage() {
    const [needs, setNeeds] = useState<SponsorNeed[]>([]);
    const [sponsors, setSponsors] = useState<SponsorProfile[]>([]);
    const [loading, setLoading] = useState(true);
    const [loadingRanking, setLoadingRanking] = useState(false);
    const [regionFilter, setRegionFilter] = useState('');
    const [categoryFilter, setCategoryFilter] = useState('Tất cả');
    const [maxCostFilter, setMaxCostFilter] = useState('');
    const [needPage, setNeedPage] = useState(1);
    const [sponsorPage, setSponsorPage] = useState(1);
    const pageSize = 6;
    const [rankedMatches, setRankedMatches] = useState<MatchResult[]>([]);
    const [rankResponse, setRankResponse] = useState<RankMatchesResponse | null>(null);
    const [showResults, setShowResults] = useState(false);
    const [matchesCached, setMatchesCached] = useState(false);
    const [updatingStatusId, setUpdatingStatusId] = useState<string | null>(null);
    const [showNeedModal, setShowNeedModal] = useState(false);
    const [showSponsorModal, setShowSponsorModal] = useState(false);
    // Esc đóng modal đang mở (nhu cầu hoặc nhà tài trợ).
    useEscapeKey(showNeedModal, () => setShowNeedModal(false));
    useEscapeKey(showSponsorModal, () => setShowSponsorModal(false));
    const [needForm, setNeedForm] = useState({ title: '', description: '', category: 'education_equipment', urgency: 'medium', cost_estimate: '', location: '', tags: '', apply_url: '' });
    const [sponsorForm, setSponsorForm] = useState({ name: '', description: '', focus_areas: '', budget_amount: '', location: '', website_url: '', contact_email: '' });
    useEffect(() => {
        fetchData();
        fetchCachedRankings();
    }, []);
    const fetchData = async () => {
        try {
            setLoading(true);
            const [needsRes, sponsorsRes] = await Promise.all([
                impactMatchService.getNeeds({ limit: 50 }),
                impactMatchService.getSponsors({ limit: 50 }),
            ]);
            setNeeds(needsRes.items || []);
            setSponsors(sponsorsRes.items || []);
        }
        catch (error) {
            console.error('Error fetching ImpactMatch data:', error);
            toast.error('Không thể tải dữ liệu ImpactMatch');
        }
        finally {
            setLoading(false);
        }
    };
    const fetchCachedRankings = async () => {
        try {
            const cached = await impactMatchService.getCachedRankings();
            if (cached && cached.ranked_matches && cached.ranked_matches.length > 0) {
                setRankedMatches(cached.ranked_matches);
                setRankResponse(cached);
                setShowResults(true);
                setMatchesCached(true);
            }
        }
        catch (error) {
            console.error('Error fetching cached rankings:', error);
        }
    };
    const handleRank = async () => {
        if (needs.length === 0 || sponsors.length === 0) {
            toast.warning('Cần có đủ dữ liệu nhu cầu và nhà tài trợ để ghép nối');
            return;
        }
        try {
            setLoadingRanking(true);
            setShowResults(true);
            setRankResponse(null);
            setRankedMatches([]);
            toast.info('AI đang phân tích và xếp hạng...');
            const response = await impactMatchService.rankMatches({
                region: regionFilter || undefined,
                category: categoryFilter !== 'Tất cả' ? categoryFilter : undefined,
                max_results: 15,
                max_cost: maxCostFilter ? Number(maxCostFilter) : undefined,
            });
            setRankResponse(response);
            setRankedMatches(response.ranked_matches || []);
            if (response.degraded) {
                toast.warning('AI đang ngoại tuyến — hiển thị kết quả dự phòng');
            }
            else if (response.ranked_matches?.length > 0) {
                toast.success(`Tìm thấy ${response.ranked_matches.length} cặp ghép phù hợp!`);
            }
            else {
                toast.info('Chưa tìm thấy cặp ghép phù hợp');
            }
        }
        catch (error) {
            console.error('Error ranking matches:', error);
            toast.error('Lỗi khi xếp hạng ghép nối');
        }
        finally {
            setLoadingRanking(false);
        }
    };
    const handleCreateNeed = async () => {
        if (!needForm.title || !needForm.description || !needForm.category) {
            toast.error('Vui lòng điền đầy đủ thông tin bắt buộc');
            return;
        }
        try {
            const tagsArr = needForm.tags ? needForm.tags.split(',').map(t => t.trim()).filter(Boolean) : [];
            await impactMatchService.createNeed({
                title: needForm.title,
                description: needForm.description,
                category: needForm.category,
                urgency: needForm.urgency as any,
                cost_estimate: Number(needForm.cost_estimate) || 0,
                location: needForm.location,
                tags: tagsArr,
                apply_url: needForm.apply_url,
            });
            toast.success('Đã tạo nhu cầu mới');
            setShowNeedModal(false);
            setNeedForm({ title: '', description: '', category: 'education_equipment', urgency: 'medium', cost_estimate: '', location: '', tags: '', apply_url: '' });
            fetchData();
        }
        catch (error) {
            toast.error('Không thể tạo nhu cầu');
        }
    };
    const handleCreateSponsor = async () => {
        if (!sponsorForm.name || !sponsorForm.focus_areas || !sponsorForm.budget_amount) {
            toast.error('Vui lòng điền đầy đủ thông tin bắt buộc');
            return;
        }
        try {
            const focusAreasArr = sponsorForm.focus_areas.split(',').map(t => t.trim()).filter(Boolean);
            await impactMatchService.createSponsor({
                name: sponsorForm.name,
                description: sponsorForm.description,
                focus_areas: focusAreasArr,
                budget_amount: Number(sponsorForm.budget_amount) || 0,
                location: sponsorForm.location,
                website_url: sponsorForm.website_url,
                contact_email: sponsorForm.contact_email,
            });
            toast.success('Đã tạo hồ sơ nhà tài trợ mới');
            setShowSponsorModal(false);
            setSponsorForm({ name: '', description: '', focus_areas: '', budget_amount: '', location: '', website_url: '', contact_email: '' });
            fetchData();
        }
        catch (error) {
            toast.error('Không thể tạo nhà tài trợ');
        }
    };
    const formatCurrency = (amount: number) => {
        return new Intl.NumberFormat('vi-VN', { style: 'currency', currency: 'VND' }).format(amount);
    };
    const UrgencyBadge = ({ urgency }: {
        urgency: string;
    }) => (<span className={`px-2 py-1 rounded-full text-xs font-bold border ${URGENCY_COLORS[urgency] || URGENCY_COLORS.medium}`}>
      {URGENCY_LABELS[urgency] || urgency}
    </span>);
    const StatusBadge = ({ status }: {
        status?: string;
    }) => {
        const key = (status || 'open').toLowerCase();
        return (<span className={`px-2 py-0.5 rounded-full text-[10px] font-bold border whitespace-nowrap ${NEED_STATUS_COLORS[key] || NEED_STATUS_COLORS.open}`}>
        {NEED_STATUS_LABELS[key] || key}
      </span>);
    };
    const handleNeedStatusChange = async (need: SponsorNeed, status: string) => {
        if (status === String(need.status || 'open').toLowerCase())
            return;
        if (status === 'closed' && !window.confirm(`Đóng hồ sơ nhu cầu "${need.title}"? Nhu cầu sẽ ẩn khỏi danh sách đang mở.`))
            return;
        setUpdatingStatusId(need.id);
        try {
            await impactMatchService.updateNeedStatus(need.id, status as NeedLifecycleStatus);
            toast.success(`Đã chuyển trạng thái: ${NEED_STATUS_LABELS[status] || status}`);
            setNeeds(prev => prev.map(n => n.id === need.id ? { ...n, status } : n));
            // closed bị ẩn khỏi bộ lọc open → tải lại để khớp danh sách.
            if (status === 'closed')
                await fetchData();
        }
        catch (error) {
            toast.error(error instanceof Error ? error.message : 'Không đổi được trạng thái nhu cầu');
        }
        finally {
            setUpdatingStatusId(null);
        }
    };
    const NeedCard = ({ need }: {
        need: SponsorNeed;
    }) => (<div className="rounded-2xl border border-border/80 bg-card p-4 shadow-sm hover:shadow-md transition-all hover:border-foreground/20 relative flex flex-col justify-between">
      <div className="absolute top-3 right-3 z-10 flex items-center gap-1.5">
        <BookmarkButton targetType="impact_need" targetId={need.id} size="sm"/>
      </div>
      <div>
        <div className="flex items-center gap-2 mb-2 pr-12 flex-wrap">
          <UrgencyBadge urgency={need.urgency}/>
          <StatusBadge status={need.status}/>
          <span className="px-2 py-0.5 bg-muted rounded-full text-[10px] font-medium text-foreground/80 truncate max-w-[120px]">
            {need.category}
          </span>
        </div>
        <h4 className="font-bold text-sm sm:text-base text-foreground mb-1.5 line-clamp-1">{need.title}</h4>
        <p className="text-xs text-muted-foreground line-clamp-2 mb-3 min-h-[2.5rem] leading-relaxed">
          {need.description || 'Chưa có mô tả cho nhu cầu này.'}
        </p>
        <div className="flex flex-wrap gap-1 mb-3 min-h-[1.75rem]">
          {need.tags?.slice(0, 3).map(tag => (<span key={tag} className="px-1.5 py-0.5 bg-card/60 border border-border rounded text-[10px] text-muted-foreground">
              {tag}
            </span>))}
        </div>
      </div>

      <div className="pt-2.5 border-t border-border/80 flex flex-wrap items-center justify-between gap-2 text-xs">
        <div className="flex shrink-0 items-center gap-1 font-semibold text-accent">
          <DollarSign className="w-3.5 h-3.5"/>
          <span>{formatCurrency(Number(need.cost_estimate))}</span>
        </div>
        <div className="flex min-w-0 items-center gap-1 text-muted-foreground text-[11px]">
          <MapPin className="w-3 h-3 shrink-0 text-muted-foreground"/>
          <span className="truncate">{need.location || 'Toàn quốc'}</span>
        </div>
      </div>

      <div className="mt-2.5 pt-2.5 border-t border-border/60">
        <label className="mb-1 block text-[10px] font-bold uppercase tracking-wider text-muted-foreground">
          Trạng thái nhu cầu
        </label>
        <select
          value={(need.status || 'open').toLowerCase()}
          disabled={updatingStatusId === need.id}
          onChange={(e) => handleNeedStatusChange(need, e.target.value)}
          aria-label={`Đổi trạng thái nhu cầu ${need.title}`}
          className="form-select h-9 w-full rounded-lg text-xs disabled:opacity-50"
        >
          {Object.entries(NEED_STATUS_LABELS).map(([value, label]) => (
            <option key={value} value={value}>{label}</option>
          ))}
        </select>
      </div>
    </div>);
    const SponsorCard = ({ sponsor }: {
        sponsor: SponsorProfile;
    }) => (<div className="rounded-2xl border border-border/80 bg-card p-4 shadow-sm hover:shadow-md transition-all hover:border-foreground/20 relative flex flex-col justify-between">
      <div className="absolute top-3 right-3 z-10 flex items-center gap-1.5">
        <BookmarkButton targetType="impact_sponsor" targetId={sponsor.id} size="sm"/>
      </div>
      <div>
        <div className="flex items-center gap-1.5 mb-2 pr-12">
          <h4 className="font-bold text-sm sm:text-base text-foreground line-clamp-1">{sponsor.name}</h4>
          {sponsor.is_verified && (<CheckCircle className="w-4 h-4 text-accent shrink-0"/>)}
        </div>
        <p className="text-xs text-muted-foreground line-clamp-2 mb-3 min-h-[2.5rem] leading-relaxed">
          {sponsor.description || 'Chưa có mô tả cho nhà tài trợ này.'}
        </p>
        <div className="flex flex-wrap gap-1 mb-3 min-h-[1.75rem]">
          {sponsor.focus_areas?.slice(0, 3).map(fa => (<span key={fa} className="px-2 py-0.5 bg-secondary border border-border rounded-md text-[10px] font-medium text-foreground/70">
              {fa}
            </span>))}
        </div>
      </div>

      <div className="pt-2.5 border-t border-border/80 flex h-6 items-center justify-between gap-2 text-xs">
        <div className="flex shrink-0 items-center gap-1 font-semibold text-accent">
          <DollarSign className="w-3.5 h-3.5"/>
          <span>{formatCurrency(Number(sponsor.budget_amount))}</span>
        </div>
        <div className="flex min-w-0 items-center gap-1 text-muted-foreground text-[11px]">
          <MapPin className="w-3 h-3 shrink-0 text-muted-foreground"/>
          <span className="truncate">{sponsor.location || 'Toàn quốc'}</span>
        </div>
      </div>
    </div>);
    const MatchResultCard = ({ match, idx }: {
        match: MatchResult;
        idx: number;
    }) => {
        const need = match.need;
        const sponsor = match.sponsor;
        return (<Card className="border-border bg-gradient-to-b from-secondary/40 to-background">
        <CardHeader className="pb-3">
          <div className="flex items-center justify-between">
            <CardTitle className="text-lg">#{idx + 1} — {need?.title || match.need_id}</CardTitle>
            <div className="flex items-center gap-2 bg-secondary border border-border px-3 py-1 rounded-full">
              <TrendingUp className="w-4 h-4 text-foreground/70"/>
              <span className="font-bold text-foreground">{Math.round(match.match_score)}%</span>
            </div>
          </div>
        </CardHeader>
        <CardContent>
          <div className="grid grid-cols-1 md:grid-cols-2 gap-6 mb-4">
            <div className="space-y-2">
              <h4 className="text-xs font-semibold text-muted-foreground uppercase">Nhu cầu</h4>
              <p className="font-semibold">{need?.title || match.need_id}</p>
              <p className="text-sm text-foreground/60 line-clamp-2">{need?.description || ''}</p>
              <div className="flex items-center gap-4 text-xs text-foreground/50">
                <span>Chi phí: {formatCurrency(need?.cost_estimate || 0)}</span>
                <span>Danh mục: {need?.category}</span>
              </div>
            </div>
            <div className="space-y-2">
              <h4 className="text-xs font-semibold text-muted-foreground uppercase">Nhà tài trợ</h4>
              <p className="font-semibold">{sponsor?.name || match.sponsor_id}</p>
              <p className="text-sm text-foreground/60 line-clamp-2">{sponsor?.description || ''}</p>
              <div className="flex items-center gap-4 text-xs text-foreground/50">
                <span>Ngân sách: {formatCurrency(sponsor?.budget_amount || 0)}</span>
                {sponsor?.location && <span>Khu vực: {sponsor.location}</span>}
              </div>
            </div>
          </div>

          {match.match_reasons && match.match_reasons.length > 0 && (<div className="mb-3">
              <h5 className="text-xs font-semibold text-muted-foreground uppercase mb-1.5">Lý do phù hợp</h5>
              <ul className="space-y-1">
                {match.match_reasons.map((r, i) => (<li key={i} className="flex items-start gap-2 text-sm text-foreground/70">
                    <CheckCircle className="w-4 h-4 text-accent mt-0.5 shrink-0"/>
                    <span>{r}</span>
                  </li>))}
              </ul>
            </div>)}

          {match.next_steps && match.next_steps.length > 0 && (<div>
              <h5 className="text-xs font-semibold text-muted-foreground uppercase mb-1.5">Bước tiếp theo</h5>
              <ul className="space-y-1">
                {match.next_steps.map((s, i) => (<li key={i} className="flex items-start gap-2 text-sm text-foreground/70">
                    <Clock className="w-4 h-4 text-muted-foreground mt-0.5 shrink-0"/>
                    <span>{s}</span>
                  </li>))}
              </ul>
            </div>)}
        </CardContent>
      </Card>);
    };
    return (<ContentShell>
      <HubTabBar hubId="contribute"/>
      <SectionHeader title="ImpactMatch — Ghép nhu cầu ↔ Nhà tài trợ" subtitle="Hệ thống AI giúp nguồn lực đến đúng nơi cần: kết nối nhu cầu giáo dục với nhà tài trợ phù hợp dựa trên chi phí, khu vực và lĩnh vực." icon={Target} right={<div className="flex items-center gap-3">
            <Button onClick={() => setShowNeedModal(true)} variant="outline" size="sm">
              <Plus className="w-4 h-4 mr-1"/>
              Thêm nhu cầu
            </Button>
            <Button onClick={() => setShowSponsorModal(true)} variant="outline" size="sm">
              <Plus className="w-4 h-4 mr-1"/>
              Thêm nhà tài trợ
            </Button>
          </div>}/>

      <div className="rounded-xl border border-border bg-card p-4 shadow-sm sm:p-6">
        <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-[minmax(0,1fr)_minmax(0,1fr)_minmax(0,1fr)_auto] lg:items-end">
          <div>
            <label className="mb-1 block text-[11px] font-medium uppercase leading-4 text-muted-foreground">Khu vực</label>
            <input type="text" placeholder="Ví dụ: Đồng Nai" value={regionFilter} onChange={(e) => setRegionFilter(e.target.value)} className="h-10 w-full rounded-lg border border-border bg-background px-3 text-sm outline-none focus:border-primary"/>
          </div>
          <div>
            <label className="mb-1 block text-[11px] font-medium uppercase leading-4 text-muted-foreground">Danh mục</label>
            <select value={categoryFilter} onChange={(e) => setCategoryFilter(e.target.value)} className="h-10 w-full rounded-lg border border-border bg-background px-3 text-sm outline-none focus:border-primary">
              {NEED_CATEGORIES.map(c => (<option key={c} value={c}>{c === 'Tất cả' ? c : c.replace(/_/g, ' ')}</option>))}
            </select>
          </div>
          <div>
            <label className="mb-1 block text-[11px] font-medium uppercase leading-4 text-muted-foreground">Chi phí tối đa (VND)</label>
            <input type="number" placeholder="500000000" value={maxCostFilter} onChange={(e) => setMaxCostFilter(e.target.value)} className="h-10 w-full rounded-lg border border-border bg-background px-3 text-sm outline-none focus:border-primary"/>
          </div>
          <Button onClick={handleRank} disabled={loadingRanking} variant={matchesCached ? "outline" : "default"} className={`h-10 w-full gap-2 lg:w-auto ${matchesCached ? "px-5" : "bg-primary px-5 text-primary-foreground hover:bg-primary/90"}`}>
            {loadingRanking ? (<>
                <Loader2 className="w-4 h-4 animate-spin"/>
                Đang xếp hạng...
              </>) : matchesCached ? (<>
                <RefreshCw className="w-4 h-4"/>
                Làm mới kết quả
              </>) : (<>
                <BrainCircuit className="w-4 h-4"/>
                Xếp hạng bằng AI
              </>)}
          </Button>
        </div>
      </div>

      {rankResponse?.degraded && (<div className="p-4 bg-warning/10 border border-warning/30 rounded-xl flex items-center gap-3">
          <AlertCircle className="w-5 h-5 text-warning"/>
          <span className="text-sm text-warning">
            {rankResponse.reason || 'AI đang ngoại tuyến — đang sử dụng kết quả dự phòng dựa trên tiêu chí chi phí.'}
          </span>
        </div>)}

      {showResults && rankedMatches.length > 0 && (<div className="space-y-6">
          <div className="flex items-center gap-2 text-xl font-bold">
            <Sparkles className="text-muted-foreground"/>
            <h2>Kết quả ghép nối ({rankedMatches.length} cặp)</h2>
        </div>
          <div className="space-y-4">
            {rankedMatches.map((match, idx) => (<MatchResultCard key={`${match.need_id}-${match.sponsor_id}`} match={match} idx={idx}/>))}
          </div>
        </div>)}

      {!matchesCached && !showResults && (<EmptyState title="Chưa có kết quả ghép" description="Chưa có kết quả ghép — bấm “Xếp hạng bằng AI” để chạy ngay. Kết quả tự động của AI Auto-Scheduler (12h/lần) sẽ hiển thị ở đây khi có." icon={<BrainCircuit className="w-8 h-8 text-foreground/30"/>}/>)}

      {showResults && !loadingRanking && rankedMatches.length === 0 && !rankResponse?.degraded && (<EmptyState title="Chưa tìm thấy cặp ghép" description="Cặp nhu cầu ↔ nhà tài trợ phù hợp chưa được tìm thấy. Hãy thử điều chỉnh bộ lọc hoặc thêm nhu cầu/nhà tài trợ mới." icon={<Target className="w-8 h-8 text-foreground/30"/>}/>)}

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-8">
        <div>
          <h3 className="text-lg font-semibold mb-4 pb-2 border-b border-border flex items-center gap-2">
            <Target className="w-5 h-5 text-muted-foreground"/>
            Nhu cầu ({needs.length})
          </h3>
          {loading ? (<div className="space-y-3">
              {[1, 2, 3].map(i => <Card key={i} className="border-border h-28 animate-pulse rounded-2xl"/>)}
            </div>) : needs.length > 0 ? (<div className="space-y-3">
              {needs.slice((needPage - 1) * pageSize, needPage * pageSize).map(need => <NeedCard key={need.id} need={need}/>)}
              {needs.length > pageSize && (<div className="pt-3">
                  <Pagination currentPage={needPage} totalPages={Math.ceil(needs.length / pageSize)} onPageChange={setNeedPage}/>
                </div>)}
            </div>) : (<EmptyState title="Chưa có nhu cầu nào" description="Hãy thêm nhu cầu đầu tiên để bắt đầu ghép nối." icon={<Target className="w-8 h-8 text-foreground/30"/>}/>)}
        </div>

        <div>
          <h3 className="text-lg font-semibold mb-4 pb-2 border-b border-border flex items-center gap-2">
            <TrendingUp className="w-5 h-5 text-muted-foreground"/>
            Nhà tài trợ ({sponsors.length})
          </h3>
          {loading ? (<div className="space-y-3">
              {[1, 2, 3].map(i => <Card key={i} className="border-border h-28 animate-pulse rounded-2xl"/>)}
            </div>) : sponsors.length > 0 ? (<div className="space-y-3">
              {sponsors.slice((sponsorPage - 1) * pageSize, sponsorPage * pageSize).map(sponsor => <SponsorCard key={sponsor.id} sponsor={sponsor}/>)}
              {sponsors.length > pageSize && (<div className="pt-3">
                  <Pagination currentPage={sponsorPage} totalPages={Math.ceil(sponsors.length / pageSize)} onPageChange={setSponsorPage}/>
                </div>)}
            </div>) : (<EmptyState title="Chưa có nhà tài trợ nào" description="Hãy thêm hồ sơ nhà tài trợ đầu tiên để bắt đầu." icon={<TrendingUp className="w-8 h-8 text-foreground/30"/>}/>)}
        </div>
      </div>

      {showNeedModal && (<div className="fixed inset-0 bg-background/80 backdrop-blur-sm flex items-center justify-center z-modal">
          <div className="bg-card border border-border rounded-xl p-6 w-full max-w-lg mx-4">
            <div className="flex justify-between items-center mb-4">
              <h3 className="text-lg font-bold">Thêm nhu cầu cần tài trợ</h3>
              <button onClick={() => setShowNeedModal(false)} className="p-1 rounded-lg hover:bg-card/50">
                <X className="w-5 h-5"/>
              </button>
            </div>
            <form
              onSubmit={(e) => {
                e.preventDefault();
                handleCreateNeed();
              }}
              className="space-y-4"
            >
              <div>
                <label className="text-sm font-medium mb-1 block">Tiêu đề *</label>
                <input type="text" placeholder="Ví dụ: Xây thư viện STEM cho THPT Trấn Biên" value={needForm.title} onChange={e => setNeedForm({ ...needForm, title: e.target.value })} className="h-10 w-full rounded-lg border border-border bg-background px-3 text-sm outline-none focus:border-primary"/>
              </div>
              <div>
                <label className="text-sm font-medium mb-1 block">Mô tả chi tiết *</label>
                <textarea placeholder="Mô tả mục tiêu, lợi ích..." value={needForm.description} onChange={e => setNeedForm({ ...needForm, description: e.target.value })} className="w-full px-3 py-2 bg-background border border-border rounded-lg text-sm outline-none focus:border-primary h-24 resize-none"/>
              </div>
              <div className="grid grid-cols-2 gap-4">
                <div>
                  <label className="text-sm font-medium mb-1 block">Danh mục *</label>
                  <select value={needForm.category} onChange={e => setNeedForm({ ...needForm, category: e.target.value })} className="h-10 w-full rounded-lg border border-border bg-background px-3 text-sm outline-none focus:border-primary">
                    <option value="education_equipment">Thiết bị giáo dục</option>
                    <option value="scholarship">Học bổng</option>
                    <option value="infrastructure">Cơ sở hạ tầng</option>
                    <option value="environment">Môi trường</option>
                    <option value="social_welfare">Xã hội</option>
                  </select>
                </div>
                <div>
                  <label className="text-sm font-medium mb-1 block">Độ khẩn cấp *</label>
                  <select value={needForm.urgency} onChange={e => setNeedForm({ ...needForm, urgency: e.target.value })} className="h-10 w-full rounded-lg border border-border bg-background px-3 text-sm outline-none focus:border-primary">
                    <option value="critical">Khẩn cấp</option>
                    <option value="high">Cao</option>
                    <option value="medium">Trung bình</option>
                    <option value="low">Thấp</option>
                  </select>
                </div>
              </div>
              <div>
                <label className="text-sm font-medium mb-1 block">Chi phí dự kiến (VND) *</label>
                <input type="number" placeholder="200000000" value={needForm.cost_estimate} onChange={e => setNeedForm({ ...needForm, cost_estimate: e.target.value })} className="h-10 w-full rounded-lg border border-border bg-background px-3 text-sm outline-none focus:border-primary"/>
              </div>
              <div>
                <label className="text-sm font-medium mb-1 block">Khu vực</label>
                <input type="text" placeholder="Biên Hòa, Đồng Nai" value={needForm.location} onChange={e => setNeedForm({ ...needForm, location: e.target.value })} className="h-10 w-full rounded-lg border border-border bg-background px-3 text-sm outline-none focus:border-primary"/>
              </div>
              <div>
                <label className="text-sm font-medium mb-1 block">Thẻ (tags) — cách nhau bằng dấu phẩy</label>
                <input type="text" placeholder="stem, education, library" value={needForm.tags} onChange={e => setNeedForm({ ...needForm, tags: e.target.value })} className="h-10 w-full rounded-lg border border-border bg-background px-3 text-sm outline-none focus:border-primary"/>
              </div>
              <div>
                <label className="text-sm font-medium mb-1 block">URL nguồn chính thức (provenance)</label>
                <input type="url" placeholder="https://..." value={needForm.apply_url} onChange={e => setNeedForm({ ...needForm, apply_url: e.target.value })} className="h-10 w-full rounded-lg border border-border bg-background px-3 text-sm outline-none focus:border-primary"/>
              </div>
              <div className="flex gap-3 mt-6">
                <button type="button" onClick={() => setShowNeedModal(false)} className="flex-1 px-4 py-2 bg-card/50 border border-border rounded-lg text-sm font-medium hover:bg-card transition-colors">
                  Hủy
                </button>
                <button type="submit" className="flex-1 px-4 py-2 bg-primary hover:bg-primary/90 text-primary-foreground rounded-lg text-sm font-semibold transition-colors">
                  Tạo nhu cầu
                </button>
              </div>
            </form>
          </div>
        </div>)}

      {showSponsorModal && (<div className="fixed inset-0 bg-background/80 backdrop-blur-sm flex items-center justify-center z-modal">
          <div className="bg-card border border-border rounded-xl p-6 w-full max-w-lg mx-4">
            <div className="flex justify-between items-center mb-4">
              <h3 className="text-lg font-bold">Thêm hồ sơ nhà tài trợ</h3>
              <button onClick={() => setShowSponsorModal(false)} className="p-1 rounded-lg hover:bg-card/50">
                <X className="w-5 h-5"/>
              </button>
            </div>
            <form
              onSubmit={(e) => {
                e.preventDefault();
                handleCreateSponsor();
              }}
              className="space-y-4"
            >
              <div>
                <label className="text-sm font-medium mb-1 block">Tên tổ chức *</label>
                <input type="text" placeholder="Ví dụ: Bộ Giáo dục và Đào tạo" value={sponsorForm.name} onChange={e => setSponsorForm({ ...sponsorForm, name: e.target.value })} className="h-10 w-full rounded-lg border border-border bg-background px-3 text-sm outline-none focus:border-primary"/>
              </div>
              <div>
                <label className="text-sm font-medium mb-1 block">Mô tả</label>
                <textarea placeholder="Giới thiệu ngắn về tổ chức..." value={sponsorForm.description} onChange={e => setSponsorForm({ ...sponsorForm, description: e.target.value })} className="w-full px-3 py-2 bg-background border border-border rounded-lg text-sm outline-none focus:border-primary h-20 resize-none"/>
              </div>
              <div>
                <label className="text-sm font-medium mb-1 block">Lĩnh vực tài trợ (cách nhau bằng dấu phẩy) *</label>
                <input type="text" placeholder="education, scholarship, stem" value={sponsorForm.focus_areas} onChange={e => setSponsorForm({ ...sponsorForm, focus_areas: e.target.value })} className="h-10 w-full rounded-lg border border-border bg-background px-3 text-sm outline-none focus:border-primary"/>
              </div>
              <div>
                <label className="text-sm font-medium mb-1 block">Ngân sách tối đa (VND) *</label>
                <input type="number" placeholder="1000000000" value={sponsorForm.budget_amount} onChange={e => setSponsorForm({ ...sponsorForm, budget_amount: e.target.value })} className="h-10 w-full rounded-lg border border-border bg-background px-3 text-sm outline-none focus:border-primary"/>
              </div>
              <div>
                <label className="text-sm font-medium mb-1 block">Khu vực</label>
                <input type="text" placeholder="Biên Hòa, Đồng Nai" value={sponsorForm.location} onChange={e => setSponsorForm({ ...sponsorForm, location: e.target.value })} className="h-10 w-full rounded-lg border border-border bg-background px-3 text-sm outline-none focus:border-primary"/>
              </div>
              <div>
                <label className="text-sm font-medium mb-1 block">Website</label>
                <input type="url" placeholder="https://..." value={sponsorForm.website_url} onChange={e => setSponsorForm({ ...sponsorForm, website_url: e.target.value })} className="h-10 w-full rounded-lg border border-border bg-background px-3 text-sm outline-none focus:border-primary"/>
              </div>
              <div>
                <label className="text-sm font-medium mb-1 block">Email liên hệ</label>
                <input type="email" placeholder="contact@org.vn" value={sponsorForm.contact_email} onChange={e => setSponsorForm({ ...sponsorForm, contact_email: e.target.value })} className="h-10 w-full rounded-lg border border-border bg-background px-3 text-sm outline-none focus:border-primary"/>
              </div>
              <div className="flex gap-3 mt-6">
                <button type="button" onClick={() => setShowSponsorModal(false)} className="flex-1 px-4 py-2 bg-card/50 border border-border rounded-lg text-sm font-medium hover:bg-card transition-colors">
                  Hủy
                </button>
                <button type="submit" className="flex-1 px-4 py-2 bg-primary hover:bg-primary/90 text-primary-foreground rounded-lg text-sm font-semibold transition-colors">
                  Tạo hồ sơ
                </button>
              </div>
            </form>
          </div>
        </div>)}
    </ContentShell>);
}
