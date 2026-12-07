"use client";
import React, { useState, useEffect, useCallback, useMemo, useRef } from "react";
import dynamic from "next/dynamic";
import MapMenu, { type MapMenuItem } from "@/components/map/MapMenu";
import { Search, MapPin, Map as MapIcon, X, BrainCircuit, ThermometerSun, AlertCircle, Layers, Save, Info, Maximize, Minimize, GraduationCap, BookOpen, Wifi, Atom, Leaf, Mic, MicOff, Navigation, Home as HomeIcon, Sun, Heart, ShoppingCart, CloudRain, } from "lucide-react";
import { toast } from "@/src/lib/toast";
import { logger } from "@/src/lib/logger";
import { authService } from "../../src/services/auth.service";
import { useRequireAuth } from "@/src/lib/require-auth";
import { fetchWithRetry } from "@/src/lib/fetch-with-retry";
import { unwrapApiResponse } from "@/src/lib/api-utils";
import { MAP_TOOLS, MAP_TOOL_BY_ID } from "@/components/map/tools/registry";
import type { MapTool, MapViewport } from "@/components/map/tools/types";
import { Input } from "@/components/ui/input";
import { Select } from "@/components/ui/select";
import { Textarea } from "@/components/ui/textarea";
import { Button } from "@/components/ui/button";
import { Checkbox } from "@/components/ui/checkbox";
import { VoiceSearchPopup } from "@/components/ui/VoiceSearchPopup";
import { FeaturedPinCard } from "@/components/map/FeaturedPinCard";
import { PIN_LEGEND, POI_LEGEND, getPinTheme } from "@/components/map/pin-themes";
import { DONG_NAI_CENTER, isInsideDongNai } from "@/src/lib/dongnai-geo";
const InteractiveMap = dynamic(() => import("@/components/ui/MapComponent"), {
    ssr: false,
    loading: () => (<div className="h-full w-full flex items-center justify-center bg-background">
      <span className="text-muted-foreground">Đang tải bản đồ…</span>
    </div>),
});
// Nhãn tiếng Việt cho từng loại; icon/màu lấy từ pin-themes (§44) để khớp
// tuyệt đối với ghim trên bản đồ (trước đây bảng này khai báo màu/icon riêng).
const CATEGORY_LABEL: Record<string, string> = {
    university: "Đại học / Cao đẳng",
    school: "Trường học",
    library: "Thư viện",
    bookstore: "Nhà sách",
    lab: "Phòng Lab",
    stem: "Phòng Lab",
    green: "Không gian xanh",
    park: "Không gian xanh",
    cafe: "Quán cà phê / Nơi học",
    restaurant: "Nhà hàng",
    market: "Chợ / Siêu thị",
    convenience: "Cửa hàng tiện lợi",
    wifi: "Trạm Wifi",
};
const facilityIconFor = (cat?: string) => {
    const key = String(cat || "").toLowerCase();
    const theme = getPinTheme(key);
    return {
        label: CATEGORY_LABEL[key] || cat || "Địa điểm",
        color: theme.color,
        Icon: theme.icon as React.ComponentType<{ className?: string }>,
    };
};
interface Location {
    id: string;
    name: string;
    address?: string;
    description?: string;
    category: string;
    lat: number;
    lng: number;
}
import type { FeaturedPin } from "@/components/map/FeaturedPinsLayer";
const FEATURED_LAYER_IDS = ["wifi", "green", "stem", "summer", "donate", "market"];
const PIN_LAYER_IDS = ["climate", "learning-space"];
const LAYER_ICONS: Record<string, {
    Icon: React.ComponentType<{
        className?: string;
    }>;
    color: string;
}> = {
    poi: { Icon: GraduationCap, color: "text-accent" },
    wifi: { Icon: Wifi, color: "text-warning" },
    green: { Icon: Leaf, color: "text-success" },
    stem: { Icon: Atom, color: "text-destructive" },
    summer: { Icon: Sun, color: "text-orange-500" },
    donate: { Icon: Heart, color: "text-destructive" },
    market: { Icon: ShoppingCart, color: "text-primary" },
    "learning-space": { Icon: BookOpen, color: "text-accent" },
    climate: { Icon: CloudRain, color: "text-destructive" },
};
const LAYER_OPTIONS: Array<{
    id: string;
    label: string;
}> = [
    { id: "poi", label: "Cơ sở giáo dục" },
    { id: "wifi", label: "Trạm Wifi" },
    { id: "green", label: "Thử thách xanh" },
    { id: "stem", label: "Phòng Lab STEM" },
    { id: "summer", label: "Chiến dịch mùa hè" },
    { id: "donate", label: "Quyên góp" },
    { id: "market", label: "Chợ chia sẻ" },
    { id: "learning-space", label: "Nơi học (AI)" },
    { id: "climate", label: "Rủi ro khí hậu" },
];
function SearchBar({ value, onChange }: {
    value: string;
    onChange: (v: string) => void;
}) {
    return (<div className="relative mb-3">
      <Input type="text" value={value} onChange={(e) => onChange(e.target.value)} placeholder="Tìm địa điểm (trường, thư viện, wifi ...)..." icon={Search} className="form-input input-with-icon"/>
    </div>);
}
function SearchResults({ results, onSelect, }: {
    results: Location[];
    onSelect: (loc: Location) => void;
}) {
    if (results.length === 0)
        return null;
    return (<div className="absolute top-full left-0 right-0 z-popover mt-1 max-h-64 overflow-y-auto bg-popover border border-border rounded-lg shadow-lg scrollbar-hide">
      {results.map((loc) => (<button key={loc.id} onClick={() => onSelect(loc)} className="w-full flex items-start gap-3 p-3 text-left hover:bg-muted/50 transition-colors first:rounded-t-lg last:rounded-b-lg">
          <div className="w-8 h-8 rounded-lg bg-secondary flex items-center justify-center shrink-0">
            {React.createElement(facilityIconFor(loc.category).Icon, { className: "w-4 h-4 text-primary" })}
          </div>
          <div className="min-w-0 flex-1">
            <div className="text-xs font-medium text-foreground truncate">{loc.name}</div>
            <div className="text-xs text-muted-foreground/60 mt-0.5 line-clamp-1">
              {loc.category} · {loc.address || "Chưa có địa chỉ"}
            </div>
          </div>
        </button>))}
    </div>);
}
function CategoryChips({ categories, active, onSelect, }: {
    categories: string[];
    active: string;
    onSelect: (c: string) => void;
}) {
    const chips = ["all", ...categories];
    return (<div className="flex flex-wrap gap-2">
      {chips.map((c) => {
            const on = active === c;
            return (<button key={c} onClick={() => onSelect(c)} className={`px-3 py-1.5 text-xs font-medium rounded-full capitalize transition-all ${on
                    ? "bg-primary text-primary-foreground shadow"
                    : "bg-muted/30 text-muted-foreground hover:bg-muted border-border"}`}>
            {c === "all" ? "Tất cả" : c}
          </button>);
        })}
    </div>);
}
function AiPanel({ open, onClose, analysis, loading }: {
    open: boolean;
    onClose: () => void;
    analysis: any;
    loading: boolean;
}) {
    if (!open)
        return null;
    return (<div className="fixed inset-y-0 right-0 z-drawer w-96 max-w-[95vw] bg-card border-l border-border flex flex-col">
      <div className="flex items-center justify-between p-4 border-b border-border">
        <h3 className="font-semibold text-foreground flex items-center gap-2">
          <BrainCircuit className="w-5 h-5 text-primary"/> Phân tích khu vực AI
        </h3>
        <button onClick={onClose} className="p-1 rounded-lg hover:bg-muted text-muted-foreground">
          <X className="w-4 h-4"/>
        </button>
      </div>
      <div className="flex-1 overflow-y-auto scrollbar-hide p-4 space-y-4">
        {loading ? (<div className="space-y-2 text-sm text-muted-foreground">
            <div className="h-4 bg-muted rounded animate-pulse"/>
            <div className="h-3 bg-muted rounded animate-pulse w-5/6"/>
            <div className="h-3 bg-muted rounded animate-pulse w-4/6"/>
          </div>) : analysis ? (<>
            {analysis.density_score !== null && analysis.density_score !== undefined && (<div className="flex items-center gap-2">
                <ThermometerSun className="w-5 h-5 text-primary"/>
                <span className="text-sm font-medium">
                  Mật độ: <b className="text-foreground">{analysis.density_score}</b> địa điểm/km²
                </span>
              </div>)}
            {analysis.stats?.total !== undefined && (<div className="flex flex-wrap gap-1.5 text-[11px]">
                <span className="rounded-full bg-muted px-2 py-0.5 text-muted-foreground">
                  {analysis.stats.total} địa điểm trong dữ liệu
                </span>
                {analysis.stats.density_per_km2 !== null && analysis.stats.density_per_km2 !== undefined && (<span className="rounded-full bg-muted px-2 py-0.5 text-muted-foreground">
                    {analysis.stats.density_per_km2} điểm/km²
                  </span>)}
                {Object.entries(analysis.stats.by_category || {}).slice(0, 5).map(([name, count]) => (<span key={name} className="rounded-full bg-primary/10 px-2 py-0.5 text-primary">
                    {name}: {String(count)}
                  </span>))}
              </div>)}
            {analysis.degraded && (<div className="flex items-start gap-2 rounded-lg border border-warning/30 bg-warning/10 p-2 text-[11px] text-warning">
                <AlertCircle className="w-3 h-3 mt-0.5 shrink-0"/>
                <span>
                  {analysis.reason || "Dữ liệu còn mỏng — chỉ hiển thị số liệu đếm được, không suy diễn thêm."}
                </span>
              </div>)}
            {analysis.summary && (<p className="text-sm text-muted-foreground leading-relaxed">{analysis.summary}</p>)}
            {analysis.recommendations && analysis.recommendations.length > 0 && (<div className="space-y-1">
                <p className="text-xs font-semibold text-muted-foreground uppercase">Ghi nhận từ dữ liệu</p>
                {analysis.recommendations.map((r: any, i: number) => (<div key={i} className="text-sm text-muted-foreground/70">• {r}</div>))}
              </div>)}
          </>) : (<p className="text-sm text-muted-foreground/60">
            Nhấn "Phân tích AI" để xem số liệu đếm được trong khu vực đang xem.
          </p>)}
      </div>
    </div>);
}
function ToolTab({ tool, isActive, onClick, count, }: {
    tool: MapTool;
    isActive: boolean;
    onClick: () => void;
    count?: number;
}) {
    const Icon = tool.icon;
    const showCount = count && count > 0 && !isActive;
    return (<button onClick={onClick} aria-pressed={isActive} title={tool.longDescription} className={`group relative flex w-full flex-col items-center gap-1 rounded-lg border px-1.5 py-2 text-center text-[10px] font-medium leading-tight transition-all ${isActive
            ? "border-primary/40 bg-primary/15 text-primary shadow-sm"
            : "border-border/60 bg-background/40 text-muted-foreground hover:border-primary/30 hover:bg-muted/40 hover:text-foreground"}`}>
      <Icon className={`h-3.5 w-3.5 shrink-0 ${isActive ? "text-primary" : "text-muted-foreground/70 group-hover:text-foreground"}`}/>
      <span className="w-full break-words line-clamp-2">{tool.label}</span>
      {showCount && (<span className="absolute right-1 top-1 flex h-4 min-w-[1rem] items-center justify-center rounded-full bg-destructive px-1 text-[10px] font-bold text-destructive-foreground">
          {count}
        </span>)}
    </button>);
}
function getResultCount(toolId: string, result: any): number | undefined {
    if (!result)
        return undefined;
    if (toolId === "climate")
        return result?.risk_ranking?.length;
    if (Array.isArray(result))
        return result.length;
    return undefined;
}
export default function MapPage() {
    const { user } = useRequireAuth("/auth/login");
    const [activeTool, setActiveTool] = useState("home");
    const [viewport, setViewport] = useState<MapViewport | null>(null);
    const [toolResults, setToolResults] = useState<Record<string, any>>({});
    const [toolLoading, setToolLoading] = useState<Record<string, boolean>>({});
    const [toolError, setToolError] = useState<Record<string, string | null>>({});
    const [enabledLayers, setEnabledLayers] = useState<Set<string>>(new Set(["poi", "wifi", "green", "stem", "summer", "donate", "market"]));
    const [showPinLegend, setShowPinLegend] = useState(false);
    const toggleLayer = useCallback((id: string) => {
        setEnabledLayers((prev) => {
            const next = new Set(prev);
            if (next.has(id))
                next.delete(id);
            else
                next.add(id);
            return next;
        });
    }, []);
    const enableLayer = useCallback((id: string) => {
        setEnabledLayers((prev) => {
            if (prev.has(id))
                return prev;
            const next = new Set(prev);
            next.add(id);
            return next;
        });
    }, []);
    const menuBodyRef = useRef<HTMLDivElement>(null);
    const [menuOpen, setMenuOpen] = useState(false);
    const [menuTab, setMenuTab] = useState<"map" | "directions">("map");
    const [directionsSlot, setDirectionsSlot] = useState<HTMLDivElement | null>(null);
    useEffect(() => {
        if (typeof window !== "undefined" && window.innerWidth >= 1024) {
            setMenuOpen(true);
        }
    }, []);
    useEffect(() => {
        if (typeof window !== "undefined") {
            const params = new URLSearchParams(window.location.search);
            const toolParam = params.get("tool");
            if (toolParam && MAP_TOOL_BY_ID[toolParam]) {
                setActiveTool(toolParam);
                setMenuTab("map");
                setMenuOpen(true);
                setEnabledLayers((prev) => {
                    if (prev.has(toolParam))
                        return prev;
                    const next = new Set(prev);
                    next.add(toolParam);
                    return next;
                });
            }
            else if (toolParam) {
                setActiveTool("home");
                setMenuTab("map");
                setMenuOpen(true);
                const nextUrl = new URL(window.location.href);
                nextUrl.searchParams.delete("tool");
                window.history.replaceState({}, "", nextUrl);
            }
        }
    }, []);
    const ensureToolState = useCallback((toolId: string) => {
        if (toolId !== "home" && toolResults[toolId] === undefined) {
            setToolResults((prev) => ({ ...prev, [toolId]: null }));
            setToolLoading((prev) => ({ ...prev, [toolId]: false }));
            setToolError((prev) => ({ ...prev, [toolId]: null }));
        }
    }, [toolResults]);
    useEffect(() => {
        ensureToolState(activeTool);
    }, [activeTool]);
    const handleToolChange = (toolId: string) => {
        setActiveTool(toolId);
        if (toolId !== "home")
            enableLayer(toolId);
        if (typeof window !== "undefined") {
            const url = new URL(window.location.href);
            if (toolId === "home")
                url.searchParams.delete("tool");
            else
                url.searchParams.set("tool", toolId);
            window.history.replaceState({}, "", url);
        }
        menuBodyRef.current?.scrollTo(0, 0);
    };
    const handleMenuTabChange = (tab: "map" | "directions") => {
        setMenuTab(tab);
        setMenuOpen(true);
        menuBodyRef.current?.scrollTo(0, 0);
    };
    const openDirections = useCallback(() => {
        setMenuTab("directions");
        setMenuOpen(true);
    }, []);
    const handleFeaturedPinClick = useCallback((pin: FeaturedPin) => {
        setSelectedFeaturedPin(pin);
        setMenuTab("map");
        setMenuOpen(true);
    }, []);
    const handleToolResult = useCallback((toolId: string, data: any) => {
        setToolResults((prev) => ({
            ...prev,
            [toolId]: typeof data === "function" ? data(prev[toolId]) : data,
        }));
    }, []);
    const handleToolLoading = useCallback((toolId: string, loading: boolean) => {
        setToolLoading((prev) => ({ ...prev, [toolId]: loading }));
    }, []);
    const handleToolError = useCallback((toolId: string, error: string | null) => {
        setToolError((prev) => ({ ...prev, [toolId]: error }));
    }, []);
    const [locations, setLocations] = useState<Location[]>([]);
    const [categories, setCategories] = useState<string[]>([]);
    const [categoriesLoaded, setCategoriesLoaded] = useState(false);
    const [categoryCounts, setCategoryCounts] = useState<Record<string, number>>({});
    const [mapStats, setMapStats] = useState<any>(null);
    const [searchTerm, setSearchTerm] = useState("");
    const [activeCategory, setActiveCategory] = useState("all");
    const [selectedLocation, setSelectedLocation] = useState<Location | null>(null);
    const [loading, setLoading] = useState(false);
    const [showHeatmap, setShowHeatmap] = useState(false);
    const [showAiPanel, setShowAiPanel] = useState(false);
    const [analyzing, setAnalyzing] = useState(false);
    const [aiAnalysis, setAiAnalysis] = useState<any>(null);
    const [geoJsonData, setGeoJsonData] = useState<any>(null);
    const [pinningCoord, setPinningCoord] = useState<{
        lat: number;
        lng: number;
    } | null>(null);
    const [selectedFeaturedPin, setSelectedFeaturedPin] = useState<FeaturedPin | null>(null);
    const [directionsTarget, setDirectionsTarget] = useState<{ lat: number; lng: number } | null>(null);
    const [focusTarget, setFocusTarget] = useState<{ lat: number; lng: number } | null>(null);
    const focusOnMap = useCallback((lat: number, lng: number, _zoom?: number) => {
        setFocusTarget({ lat, lng });
    }, []);
    const [pinForm, setPinForm] = useState({ name: "", category: "school", description: "", address: "" });
    const [isSavingPin, setIsSavingPin] = useState(false);
    const [featuredPins, setFeaturedPins] = useState<FeaturedPin[]>([]);
    const isLayerOn = (id: string) => enabledLayers.has(id);
    const visiblePinCategories = useMemo(() => new Set(Array.from(enabledLayers).filter((id) => FEATURED_LAYER_IDS.includes(id))), [enabledLayers]);
    const layerCounts = useMemo(() => {
        const counts: Record<string, number | string> = {
            poi: locations.length,
            "learning-space": Array.isArray(toolResults["learning-space"]) ? toolResults["learning-space"].length : "—",
            climate: toolResults?.climate?.risk_ranking?.length ?? "—",
        };
        FEATURED_LAYER_IDS.forEach((id) => {
            counts[id] = featuredPins.filter((p) => p.category === id).length;
        });
        return counts;
    }, [locations, featuredPins, toolResults]);
    const [fs, setFs] = useState(false);
    const [isRecording, setIsRecording] = useState(false);
    const [voiceResults, setVoiceResults] = useState<any[]>([]);
    const [voiceIntent, setVoiceIntent] = useState<string | null>(null);
    const [showVoiceResults, setShowVoiceResults] = useState(false);
    const recognitionRef = useRef<any>(null);
    const [voiceTranscript, setVoiceTranscript] = useState("");
    const [showVoicePopup, setShowVoicePopup] = useState(false);
    const NEARBY_LIMIT_M = 1000;
    const nearbyPois = useMemo<Location[]>(() => {
        if (!selectedLocation)
            return [];
        const a = Number(selectedLocation.lat);
        const b = Number(selectedLocation.lng);
        if (!Number.isFinite(a) || !Number.isFinite(b))
            return [];
        const toRad = (v: number) => (v * Math.PI) / 180;
        const R = 6371000;
        return locations
            .filter((p) => p.id !== selectedLocation.id)
            .map((p) => {
            const pa = Number(p.lat);
            const pb = Number(p.lng);
            if (!Number.isFinite(pa) || !Number.isFinite(pb))
                return { p, d: Infinity };
            const d = Math.acos(Math.sin(toRad(a)) * Math.sin(toRad(pa)) +
                Math.cos(toRad(a)) * Math.cos(toRad(pa)) * Math.cos(toRad(pb - b))) * R;
            return { p, d };
        })
            .filter((x) => x.d <= NEARBY_LIMIT_M)
            .sort((x, y) => x.d - y.d)
            .slice(0, 12)
            .map((x) => x.p);
    }, [selectedLocation, locations]);
    const fetchStats = useCallback(async () => {
        try {
            const res = await fetchWithRetry("/api/map/stats");
            const json = await res.json();
            const data = unwrapApiResponse<any>(json);
            if (data?.categories) {
                setCategoryCounts(data.categories);
                setMapStats(data);
            }
        }
        catch (err) {
            logger.error("Failed to fetch map stats", err);
        }
    }, []);
    const fetchCategoriesOnce = useCallback(async () => {
        const CACHE_KEY = "map_categories";
        const CACHE_TTL = 5 * 60 * 1000;
        try {
            const cached = localStorage.getItem(CACHE_KEY);
            if (cached) {
                const { data, timestamp } = JSON.parse(cached);
                if (Date.now() - timestamp < CACHE_TTL) {
                    setCategories(data);
                    setCategoriesLoaded(true);
                    return;
                }
            }
            const catRes = await fetchWithRetry("/api/map/categories");
            const catDataRes = await catRes.json();
            const catData = catDataRes.data || catDataRes;
            const categoriesList = Array.isArray(catData) ? catData : [];
            setCategories(categoriesList);
            setCategoriesLoaded(true);
            localStorage.setItem(CACHE_KEY, JSON.stringify({ data: categoriesList, timestamp: Date.now() }));
        }
        catch (error) {
            logger.error("Error fetching categories", error);
        }
    }, []);
    const lastFetchRef = useRef<{
        category: string;
        bounds: {
            minLat: number;
            maxLat: number;
            minLng: number;
            maxLng: number;
        };
    } | null>(null);
    const fetchMapData = useCallback(async (category?: string, bounds?: {
        minLat: number;
        maxLat: number;
        minLng: number;
        maxLng: number;
    }) => {
        const curCategory = category || "all";
        if (bounds &&
            lastFetchRef.current?.category === curCategory &&
            lastFetchRef.current.bounds &&
            lastFetchRef.current.bounds.minLat === bounds.minLat &&
            lastFetchRef.current.bounds.maxLat === bounds.maxLat &&
            lastFetchRef.current.bounds.minLng === bounds.minLng &&
            lastFetchRef.current.bounds.maxLng === bounds.maxLng) {
            return;
        }
        if (bounds) {
            lastFetchRef.current = {
                category: curCategory,
                bounds: { minLat: bounds.minLat, maxLat: bounds.maxLat, minLng: bounds.minLng, maxLng: bounds.maxLng },
            };
        }
        try {
            setLoading(true);
            let url = "/api/map/pois";
            const params = new URLSearchParams();
            if (category && category !== "all")
                params.set("category", category);
            if (bounds) {
                params.set("minLat", String(bounds.minLat));
                params.set("maxLat", String(bounds.maxLat));
                params.set("minLng", String(bounds.minLng));
                params.set("maxLng", String(bounds.maxLng));
            }
            const qs = params.toString();
            if (qs)
                url += "?" + qs;
            const res = await fetchWithRetry(url);
            if (!res.ok)
                throw new Error(`HTTP ${res.status}`);
            const json = await res.json();
            const data = unwrapApiResponse<any>(json);
            const list = Array.isArray(data) ? data : [];
            setLocations(list);
        }
        catch (err) {
            logger.error("Error fetching map data", err);
            toast.error("Không tải được dữ liệu bản đồ");
        }
        finally {
            setLoading(false);
        }
    }, []);
    const runAiAnalysis = useCallback(async () => {
        setAnalyzing(true);
        setAiAnalysis(null);
        setGeoJsonData(null);
        try {
            const accessToken = authService.getAccessToken();
            const bbox = viewport
                ? {
                    min_lat: viewport.minLat,
                    max_lat: viewport.maxLat,
                    min_lng: viewport.minLng,
                    max_lng: viewport.maxLng,
                }
                : {};
            const res = await fetchWithRetry("/api/map/ai-analysis", {
                method: "POST",
                headers: {
                    "Content-Type": "application/json",
                    ...(accessToken ? { Authorization: `Bearer ${accessToken}` } : {}),
                },
                body: JSON.stringify({ query: "Khu vực đang xem", ...bbox }),
            });
            if (!res.ok)
                throw new Error(`AI analysis failed: ${res.status}`);
            const json = await res.json();
            const data = unwrapApiResponse<any>(json);
            const analysis = data?.ai_analysis || data || {};
            setAiAnalysis({
                density_score: analysis.density_score ?? null,
                summary: analysis.summary,
                recommendations: analysis.recommendations || [],
                degraded: !!data?.degraded,
                reason: data?.reason || null,
                stats: data?.stats || null,
            });
            const hubs = data?.hubs;
            setGeoJsonData(hubs && hubs.type === "FeatureCollection" ? hubs : null);
        }
        catch (err) {
            logger.error("AI analysis error", err);
            toast.error("Phân tích AI thất bại");
        }
        finally {
            setAnalyzing(false);
        }
    }, [viewport]);
    const startVoiceSearch = useCallback(() => {
        const SpeechRecognition = (window as any).SpeechRecognition || (window as any).webkitSpeechRecognition;
        if (!SpeechRecognition) {
            toast.error("Trình duyệt không hỗ trợ nhận dạng giọng nói. Vui lòng dùng Chrome.");
            setShowVoicePopup(true);
            return;
        }
        const recognition = new SpeechRecognition();
        recognition.lang = "vi-VN";
        recognition.continuous = false;
        recognition.interimResults = true;
        recognition.maxAlternatives = 3;
        recognition.onresult = (event: any) => {
            let final = "";
            for (let i = 0; i < event.results.length; i++) {
                const res = event.results[i];
                if (res.isFinal) {
                    final += res[0].transcript;
                }
            }
            if (final) {
                setVoiceTranscript(final.trim());
                void sendVoiceQuery(final.trim());
            }
        };
        recognition.onerror = () => { setIsRecording(false); };
        recognition.onend = () => { setIsRecording(false); };
        try {
            recognition.start();
            setIsRecording(true);
            recognitionRef.current = recognition;
        }
        catch {
            setShowVoicePopup(true);
        }
    }, []);
    const stopVoiceSearch = useCallback(() => {
        if (recognitionRef.current) {
            try {
                recognitionRef.current.abort();
            }
            catch { }
            recognitionRef.current = null;
        }
        setIsRecording(false);
    }, []);
    useEffect(() => () => stopVoiceSearch(), [stopVoiceSearch]);
    const sendVoiceQuery = useCallback(async (text: string) => {
        setIsRecording(false);
        setShowVoiceResults(true);
        setVoiceResults([]);
        setVoiceIntent(null);
        try {
            const res = await fetchWithRetry(`/api/map/nl-search?q=${encodeURIComponent(text)}`);
            const json = await res.json();
            const data = unwrapApiResponse<any>(json);
            setVoiceResults(data.results || []);
            setVoiceIntent(data.intent?.intent || null);
            if (data.results?.length > 0) {
                const first = data.results[0];
                setSelectedLocation({
                    id: first.id, name: first.name, category: first.category,
                    lat: Number(first.lat), lng: Number(first.lng),
                    description: first.description, address: first.address,
                    rating_avg: first.rating_avg,
                } as any);
            }
            if (data.intent?.intent === "report_form") {
                toast("Báo cáo sự cố đã phát hiện — mở form báo cáo.");
            }
            else if ((data.results?.length || 0) === 0) {
                toast.info("Không tìm thấy địa điệm nào — thử từ khóa khác.");
            }
        }
        catch (err) {
            toast.error("Lỗi tìm kiếm bằng giọng nói — vui lòng thử lại.");
        }
    }, []);
    const fetchFeaturedPins = useCallback(async () => {
        try {
            const res = await fetchWithRetry("/api/map/featured-pins");
            if (!res.ok)
                throw new Error(`HTTP ${res.status}`);
            const json = await res.json();
            const data = unwrapApiResponse<any[]>(json);
            const list = Array.isArray(data) ? data : [];
            const valid = list
                .filter((p: any) => {
                    const lat = Number(p.lat);
                    const lng = Number(p.lng);
                    return Number.isFinite(lat) && Number.isFinite(lng)
                        && Math.abs(lat) <= 90 && Math.abs(lng) <= 180;
                })
                .map((p: any) => ({
                    ...p,
                    is_verified: p.isVerified ?? p.is_verified ?? false,
                    target_amount: p.targetAmount ?? p.target_amount ?? undefined,
                    current_amount: p.currentAmount ?? p.current_amount ?? undefined,
                }));
            setFeaturedPins(valid);
        }
        catch (error) {
            logger.error("Error fetching featured pins", error);
        }
    }, []);
    useEffect(() => {
        fetchStats();
        fetchCategoriesOnce();
        fetchFeaturedPins();
    }, [fetchStats, fetchCategoriesOnce, fetchFeaturedPins]);
    const handleCategoryChange = (c: string) => {
        setActiveCategory(c);
        setSelectedLocation(null);
        fetchMapData(c === "all" ? undefined : c, viewport || undefined);
    };
    const handleBoundsChange = useCallback((bounds: {
        minLat: number;
        maxLat: number;
        minLng: number;
        maxLng: number;
    }) => {
        setViewport(bounds);
        if (activeTool === "home") {
            fetchMapData(activeCategory === "all" ? undefined : activeCategory, bounds);
        }
    }, [fetchMapData, activeCategory, activeTool]);
    const handleMapClick = useCallback((lat: number, lng: number) => {
        if (selectedFeaturedPin)
            return;
        if (!authService.isLoggedIn()) {
            toast("Vui lòng đăng nhập để ghim vị trí mới", { description: "Chuyển hướng đến trang đăng nhập Google" });
            return;
        }
        setPinningCoord({ lat, lng });
        setPinForm({ name: "", category: "school", description: "", address: "" });
        setMenuTab("map");
        setMenuOpen(true);
    }, [selectedFeaturedPin]);
    const filteredLocations = useMemo(() => locations.filter((loc) => {
        const term = searchTerm.toLowerCase().trim();
        if (!term)
            return true;
        return (loc.name.toLowerCase().includes(term) ||
            (loc.category || "").toLowerCase().includes(term) ||
            (loc.address || "").toLowerCase().includes(term));
    }), [locations, searchTerm]);
    const handleSavePin = async () => {
        if (!pinForm.name || !pinningCoord) {
            toast.warning("Vui lòng nhập tên địa điểm.");
            return;
        }
        try {
            setIsSavingPin(true);
            const accessToken = authService.getAccessToken();
            const res = await fetchWithRetry("/api/map/pois", {
                method: "POST",
                headers: {
                    "Content-Type": "application/json",
                    ...(accessToken ? { Authorization: `Bearer ${accessToken}` } : {}),
                },
                body: JSON.stringify({ ...pinForm, lat: pinningCoord.lat, lng: pinningCoord.lng }),
            });
            const errJson = await res.json();
            const errData = unwrapApiResponse<any>(errJson);
            if (res.ok) {
                toast.success("Đã ghim vị trí thành công!");
                setPinningCoord(null);
                lastFetchRef.current = null;
                fetchMapData(activeCategory === "all" ? undefined : activeCategory, viewport || undefined);
            }
            else {
                toast.error((errData as any)?.message || "Lỗi khi ghim vị trí.");
            }
        }
        catch (error) {
            logger.error("Save pin error", error);
            toast.error("Lỗi khi ghim vị trí.");
        }
        finally {
            setIsSavingPin(false);
        }
    };
    const toggleFullscreen = () => {
        if (!fs && !document.fullscreenElement) {
            document.documentElement.requestFullscreen?.();
            setFs(true);
        }
        else {
            document.exitFullscreen?.();
            setFs(false);
        }
    };
    useEffect(() => {
        const onFsChange = () => setFs(!!document.fullscreenElement);
        document.addEventListener("fullscreenchange", onFsChange);
        return () => document.removeEventListener("fullscreenchange", onFsChange);
    }, []);
    const showHomeControls = activeTool === "home";
    const activeToolDef = activeTool === "home" ? null : MAP_TOOL_BY_ID[activeTool];
    const hideBase = activeToolDef?.hideBaseLayers ?? false;
    const overlayNode = useMemo(() => {
        const ids: string[] = PIN_LAYER_IDS.filter((layerId) => enabledLayers.has(layerId));
        const nodes = ids.map((toolId) => {
            const def = MAP_TOOL_BY_ID[toolId];
            if (!def)
                return null;
            return React.createElement(def.Overlay, {
                key: toolId,
                result: toolResults[toolId] ?? null,
                viewport,
                points: locations,
                loading: !!toolLoading[toolId],
                onFeatureSelect: setSelectedLocation,
            } as any);
        }).filter(Boolean);
        return nodes.length > 0 ? <>{nodes}</> : null;
    }, [enabledLayers, toolResults, toolLoading, viewport, locations]);
    const hiddenPinCategories = useMemo(() => new Set(FEATURED_LAYER_IDS.filter((id) => !enabledLayers.has(id))), [enabledLayers]);
    const toolPanelProps = activeToolDef
        ? {
            viewport,
            result: toolResults[activeTool] ?? null,
            onResult: (data: any) => handleToolResult(activeTool, data),
            loading: toolLoading[activeTool],
            setLoading: (l: boolean) => handleToolLoading(activeTool, l),
            error: toolError[activeTool],
            setError: (e: string | null) => handleToolError(activeTool, e),
            active: true,
            user,
            onFocusMap: focusOnMap,
        } as any
        : null;
    const layerPanelProps = (toolId: string) => ({
        viewport,
        result: toolResults[toolId] ?? null,
        onResult: (data: any) => handleToolResult(toolId, data),
        loading: !!toolLoading[toolId],
        setLoading: (l: boolean) => handleToolLoading(toolId, l),
        error: toolError[toolId] ?? null,
        setError: (e: string | null) => handleToolError(toolId, e),
        active: true,
        user,
        onFocusMap: focusOnMap,
    }) as any;
    const menuGroups: MapMenuItem[][] = [
        [
            { id: "map", label: "Bản đồ", icon: MapIcon, active: menuTab === "map", onClick: () => handleMenuTabChange("map") },
            { id: "directions", label: "Chỉ đường", icon: Navigation, active: menuTab === "directions", onClick: () => handleMenuTabChange("directions") },
        ],
        [
            { id: "pin-legend", label: showPinLegend ? "Đóng chú giải ghim" : "Chú giải ghim", icon: Layers, active: showPinLegend, onClick: () => setShowPinLegend(!showPinLegend) },
            { id: "ai", label: "Phân tích AI", icon: BrainCircuit, active: showAiPanel, onClick: () => {
                    handleToolChange("home");
                    setShowAiPanel(true);
                    void runAiAnalysis();
                } },
            { id: "voice", label: isRecording ? "Dừng ghi âm" : "Tìm bằng giọng nói", icon: isRecording ? MicOff : Mic, active: isRecording, onClick: () => {
                    if (isRecording)
                        stopVoiceSearch();
                    else
                        startVoiceSearch();
                } },
        ],
        [
            { id: "fullscreen", label: fs ? "Thoát toàn màn hình" : "Toàn màn hình", icon: fs ? Minimize : Maximize, active: fs, onClick: toggleFullscreen },
        ],
    ];
    if (!user)
        return null;
    return (<div className="h-dvh w-full bg-background relative overflow-hidden">
      
      <main className="absolute inset-0 z-base">
        <InteractiveMap points={hideBase || !isLayerOn("poi") ? [] : filteredLocations} selectedPoint={selectedLocation} onSelectPoint={setSelectedLocation} onMapClick={handleMapClick} showHeatmap={showHeatmap} onBoundsChange={handleBoundsChange} apiBaseUrl="/api" nearbyPoints={nearbyPois} geoJsonData={geoJsonData} featuredPins={featuredPins} onFeaturedPinClick={handleFeaturedPinClick} overlay={overlayNode} activeToolId={activeTool === "home" ? null : activeTool} visiblePinCategories={visiblePinCategories} hiddenPinCategories={hiddenPinCategories} menuSlot={directionsSlot} menuTab={menuTab} onDirectionsOpen={openDirections} directionsTarget={directionsTarget} focusTarget={focusTarget}/>
      </main>

      {/* §43: phạm vi bản đồ = Thành phố Đồng Nai. Nhắc khi người dùng pan ra ngoài. */}
      {viewport && !isInsideDongNai((viewport.minLat + viewport.maxLat) / 2, (viewport.minLng + viewport.maxLng) / 2) && (<div className="absolute left-1/2 top-3 z-popover -translate-x-1/2">
          <button type="button" onClick={() => setFocusTarget({ lat: DONG_NAI_CENTER[0], lng: DONG_NAI_CENTER[1] })} className="flex items-center gap-2 rounded-full border border-warning/40 bg-warning/15 px-3 py-1.5 text-[11px] font-semibold text-foreground shadow-md backdrop-blur-sm transition-colors hover:bg-warning/25">
            <MapPin className="h-3.5 w-3.5"/>
            Đang xem ngoài Đồng Nai — bấm để quay về
          </button>
        </div>)}

      <MapMenu open={menuOpen} onOpenChange={setMenuOpen} title={menuTab === "directions" ? "Chỉ đường" : activeToolDef?.label || "Bản đồ"} groups={menuGroups}>
        <div className="flex h-full flex-col">
          <div className={menuTab === "map" ? "flex min-h-0 flex-1 flex-col" : "hidden"}>
            <div className="shrink-0 space-y-2 border-b border-border/70 p-3">
          <div className="grid grid-cols-2 sm:grid-cols-3 gap-1.5">
            <ToolTab tool={{
                id: "home", label: "Tổng quan", longLabel: "Bản đồ chính",
                icon: HomeIcon, description: "Duyệt POI, tìm kiếm, phân tích AI",
                longDescription: "Duyệt địa điểm giáo dục, tìm kiếm, phân tích AI, tìm bằng giọng nói.",
                authRequired: false, hideBaseLayers: false, tier: "core",
                Panel: (() => null) as any, Overlay: (() => null) as any,
            } as MapTool} isActive={activeTool === "home"} onClick={() => handleToolChange("home")}/>
            {MAP_TOOLS.map((tool) => (<ToolTab key={tool.id} tool={tool} isActive={activeTool === tool.id} onClick={() => handleToolChange(tool.id)} count={getResultCount(tool.id, toolResults[tool.id])}/>))}
          </div>
            </div>
            <div ref={menuBodyRef} className="min-h-0 flex-1 space-y-4 overflow-y-auto scrollbar-thin p-4">

        
          {selectedFeaturedPin && (<FeaturedPinCard pin={selectedFeaturedPin} onClose={() => setSelectedFeaturedPin(null)} onGo={(href) => {
                setSelectedFeaturedPin(null);
                window.location.href = href;
            }} onOpenTool={(toolId) => {
                setFocusTarget({ lat: selectedFeaturedPin.lat, lng: selectedFeaturedPin.lng });
                setSelectedFeaturedPin(null);
                handleToolChange(toolId);
            }} onRoute={(pin) => {
                setDirectionsTarget({ lat: pin.lat, lng: pin.lng });
            }}/>)}

          {pinningCoord && (<div className="card-surface p-3">
              <div className="flex items-center justify-between mb-2">
                <h3 className="text-sm font-semibold text-foreground">Ghim vị trí mới</h3>
                <button onClick={() => setPinningCoord(null)} aria-label="Đóng" className="p-1 rounded-lg hover:bg-muted/50 text-muted-foreground/60">
                  <X className="w-3 h-3"/>
                </button>
              </div>
              <p className="text-[11px] text-muted-foreground/60 mb-2">
                {pinningCoord.lat.toFixed(5)}, {pinningCoord.lng.toFixed(5)}
              </p>
              <label className="label-form block mb-1">Tên địa điểm</label>
              <Input type="text" value={pinForm.name} onChange={(e) => setPinForm({ ...pinForm, name: e.target.value })} placeholder="VD: Thư viện ABC" className="form-input mb-2"/>
              <label className="label-form block mb-1">Danh mục</label>
              <Select value={pinForm.category} onChange={(e) => setPinForm({ ...pinForm, category: e.target.value })} className="form-select mb-2">
                {categoriesLoaded && categories.map((c) => (<option key={c} value={c}>{c}</option>))}
              </Select>
              <label className="label-form block mb-1">Địa chỉ</label>
              <Input type="text" value={pinForm.address} onChange={(e) => setPinForm({ ...pinForm, address: e.target.value })} placeholder="Số nhà, đường, phường..." className="form-input mb-2"/>
              <label className="label-form block mb-1">Mô tả</label>
              <Textarea value={pinForm.description} onChange={(e) => setPinForm({ ...pinForm, description: e.target.value })} placeholder="Mô tả ngắn gọn (giờ mở cửa, tiện ích...)" rows={2} className="form-textarea mb-2"/>
              <div className="flex gap-2 pt-1">
                <Button onClick={() => setPinningCoord(null)} variant="outline" className="flex-1 h-9 text-xs font-medium">
                  Hủy
                </Button>
                <Button onClick={handleSavePin} disabled={isSavingPin || !pinForm.name} loading={isSavingPin} icon={<Save className="w-3 h-3"/>} loadingText="ĐANG LƯU..." className="flex-1 h-9 text-xs font-semibold bg-primary">
                  Lưu địa điểm
                </Button>
              </div>
            </div>)}

          {showHomeControls ? (<>
              <div className="card-surface p-3 space-y-2">
                <div className="flex items-center justify-between">
                  <h3 className="flex items-center gap-1.5 text-xs font-semibold text-foreground">
                    <Layers className="w-3.5 h-3.5 text-primary"/> Lớp ghim
                  </h3>
                  <span className="text-[10px] text-muted-foreground/60">
                    {LAYER_OPTIONS.filter((l) => enabledLayers.has(l.id)).length}/{LAYER_OPTIONS.length} đang bật
                  </span>
                </div>
                <div className="space-y-0.5">
                  {LAYER_OPTIONS.map((layer) => {
                    const theme = getPinTheme(layer.id);
                    const layerIcon = LAYER_ICONS[layer.id];
                    const Icon = layerIcon ? layerIcon.Icon : theme.icon;
                    const iconColor = layerIcon ? layerIcon.color : theme.color;
                    const on = isLayerOn(layer.id);
                    const isPoi = layer.id === "poi";
                    return (<div key={layer.id} className="rounded-lg transition-colors hover:bg-muted/30">
                        <label className="flex cursor-pointer items-center gap-2 p-1.5">
                          <Checkbox checked={on} onCheckedChange={() => toggleLayer(layer.id)}/>
                          <Icon className={`h-3.5 w-3.5 shrink-0 ${iconColor}`}/>
                          <span className="min-w-0 flex-1 truncate text-xs text-foreground">{layer.label}</span>
                          <span className="shrink-0 text-[10px] tabular-nums text-muted-foreground/60">
                            {layerCounts[layer.id] ?? "—"}
                          </span>
                        </label>
                        {isPoi && on && (<div className="flex gap-1.5 pb-1.5 pl-[2.15rem] pr-1.5">
                            <button onClick={() => setShowHeatmap(false)} aria-pressed={!showHeatmap} className={`rounded-full px-2 py-0.5 text-[10px] font-medium transition-colors ${!showHeatmap ? "bg-primary text-primary-foreground" : "bg-muted/40 text-muted-foreground hover:text-foreground"}`}>
                              Cụm ghim
                            </button>
                            <button onClick={() => setShowHeatmap(true)} aria-pressed={showHeatmap} className={`rounded-full px-2 py-0.5 text-[10px] font-medium transition-colors ${showHeatmap ? "bg-primary text-primary-foreground" : "bg-muted/40 text-muted-foreground hover:text-foreground"}`}>
                              Lớp nhiệt
                            </button>
                          </div>)}
                      </div>);
                })}
                </div>
              </div>

              
              <div className="relative">
                <SearchBar value={searchTerm} onChange={setSearchTerm}/>
                {searchTerm.trim() && (<SearchResults results={filteredLocations.slice(0, 8)} onSelect={(loc) => { setSelectedLocation(loc); setSearchTerm(""); }}/>)}
              </div>

              
              <CategoryChips categories={categories} active={activeCategory} onSelect={handleCategoryChange}/>

              
              {selectedLocation && (<div className="card-surface p-3 card-equal">
                  <div className="flex items-start gap-3">
                    <div className="w-10 h-10 rounded-lg bg-secondary flex items-center justify-center shrink-0">
                      {React.createElement(facilityIconFor(selectedLocation.category).Icon, {
                        className: `w-5 h-5 ${facilityIconFor(selectedLocation.category).color}`,
                    })}
                    </div>
                    <div className="min-w-0 flex-1">
                      <h3 className="font-medium text-foreground text-sm">{selectedLocation.name}</h3>
                      {selectedLocation.category && (<div className="text-xs px-1.5 py-0.5 rounded-full bg-muted/30 text-muted-foreground/70">
                          {selectedLocation.category}
                        </div>)}
                      {selectedLocation.address && (<p className="text-xs text-muted-foreground/65 mt-1">{selectedLocation.address}</p>)}
                      {selectedLocation.description && (<p className="text-xs text-muted-foreground/60 mt-1 line-clamp-2">
                          {selectedLocation.description}
                        </p>)}
                    </div>
                    <button onClick={() => setSelectedLocation(null)} className="p-1 rounded-lg hover:bg-muted/50 text-muted-foreground/60">
                      <X className="w-3 h-3"/>
                    </button>
                  </div>
                </div>)}

              {mapStats && (<div className="p-3 rounded-xl bg-muted/10 border border-border">
                  <div className="flex items-center gap-2 text-xs font-semibold text-foreground mb-2">
                    <Info className="w-3.5 h-3.5"/>
                    <span>Thống kê khu vực</span>
                  </div>
                  <div className="grid grid-cols-2 gap-x-3 gap-y-1 text-xs">
                    {Object.entries(categoryCounts).map(([k, v]) => (<div key={k} className="flex justify-between">
                        <span className="capitalize text-muted-foreground/60">{k}</span>
                        <b className="text-foreground">{v as number}</b>
                      </div>))}
                  </div>
                </div>)}
            </>) : activeToolDef ? (<activeToolDef.Panel {...toolPanelProps!}/>) : null}
            </div>
          </div>
          <div ref={setDirectionsSlot} className={menuTab === "directions" ? "flex min-h-0 flex-1 flex-col" : "hidden"}/>
        </div>
      </MapMenu>

      <div className="hidden">
        {["learning-space", "climate"].map((layerId) => {
            if (!enabledLayers.has(layerId) || activeTool === layerId)
                return null;
            const layerDef = MAP_TOOL_BY_ID[layerId];
            return layerDef ? React.createElement(layerDef.Panel, { key: layerId, ...layerPanelProps(layerId) }) : null;
        })}
      </div>

      
      {showPinLegend && (<div className="absolute bottom-6 right-[calc(var(--edumap-map-panel-w,3.5rem)+0.5rem)] z-popover w-64 max-w-[calc(100vw-1.5rem)] bg-card border border-border rounded-xl shadow-xl overflow-hidden animate-in slide-in-from-bottom fade-in duration-200">
          <div className="p-2.5 border-b border-border flex items-center justify-between">
            <h4 className="text-xs font-semibold text-foreground">Chú giải ghim bản đồ</h4>
            <button onClick={() => setShowPinLegend(false)} className="p-0.5 rounded hover:bg-muted text-muted-foreground">
              <X className="w-3 h-3"/>
            </button>
          </div>
          <div className="p-2.5 space-y-1">
            <p className="px-1.5 pb-1 text-[10px] font-semibold uppercase tracking-wide text-muted-foreground">
              Lớp ghim chức năng
            </p>
            {PIN_LEGEND.map(({ category: cat, label, color, icon: Icon }) => {
                const visible = enabledLayers.has(cat);
                return (<label key={cat} className="w-full flex cursor-pointer items-center gap-2 text-left text-xs p-1.5 rounded hover:bg-muted/40 transition-colors">
                  <Checkbox checked={visible} onCheckedChange={() => toggleLayer(cat)}/>
                  <div className={`w-5 h-5 flex items-center justify-center ${color}`}>
                    <Icon className="w-3 h-3"/>
                  </div>
                  <span className="flex-1 text-foreground">{label}</span>
                </label>);
            })}
            <p className="px-1.5 pb-1 pt-2 text-[10px] font-semibold uppercase tracking-wide text-muted-foreground">
              Loại địa điểm (POI)
            </p>
            {POI_LEGEND.map(({ category: cat, label, color, icon: Icon }) => (<div key={`poi-${cat}`} className="flex items-center gap-2 p-1.5 text-xs">
                <div className={`w-5 h-5 flex items-center justify-center ${color}`}>
                  <Icon className="w-3 h-3"/>
                </div>
                <span className="flex-1 text-foreground/80">{label}</span>
              </div>))}
          </div>
        </div>)}

      
      {showVoiceResults && voiceResults.length > 0 && (<div className="absolute bottom-6 right-[calc(var(--edumap-map-panel-w,3.5rem)+0.5rem)] z-popover w-80 max-w-[calc(100vw-1.5rem)] max-h-96 overflow-y-auto rounded-xl border bg-card shadow-xl">
          <div className="p-3 border-b border-border flex items-center justify-between">
            <div className="flex items-center gap-2">
              <Mic className="w-4 h-4 text-primary"/>
              <span className="text-sm font-medium text-foreground">
                Kết quả giọng nói{voiceTranscript && `: "${voiceTranscript}"`}
              </span>
            </div>
            {voiceIntent && (<span className="text-xs px-2 py-0.5 rounded-full bg-muted/30 text-muted-foreground">
                {voiceIntent === "geo_recommend" ? "Tìm địa điểm" : voiceIntent === "report_form" ? "Báo cáo" : voiceIntent === "geo_query" ? "Hỏi thông tin" : voiceIntent}
              </span>)}
            <button onClick={() => setShowVoiceResults(false)} aria-label="Đóng kết quả giọng nói" className="rounded p-1 text-muted-foreground hover:bg-muted/50" title="Đóng">
              <X className="w-3.5 h-3.5"/>
            </button>
          </div>
          <div className="p-2 space-y-2">
            {voiceResults.map((poi: any) => (<button key={poi.id} onClick={() => {
                    setSelectedLocation({
                        id: poi.id, name: poi.name, category: poi.category,
                        lat: Number(poi.lat), lng: Number(poi.lng),
                        description: poi.description, address: poi.address,
                        rating_avg: poi.rating_avg,
                    } as any);
                    setShowVoiceResults(false);
                }} className="w-full text-left p-3 rounded-lg border border-border hover:bg-muted/30 transition-colors">
                <div className="flex items-center gap-2">
                  <MapPin className="w-4 h-4 text-primary flex-shrink-0"/>
                  <span className="font-medium text-foreground">{poi.name}</span>
                </div>
                {poi.address && (<p className="text-xs text-muted-foreground mt-1">{poi.address}</p>)}
                {poi.distance_m !== undefined && (<p className="text-xs text-muted-foreground/60 mt-0.5">
                    Cách {poi.distance_m} m
                  </p>)}
              </button>))}
          </div>
        </div>)}

      
      {showHomeControls && (<AiPanel open={showAiPanel} onClose={() => setShowAiPanel(false)} analysis={aiAnalysis} loading={analyzing}/>)}

      <VoiceSearchPopup open={showVoicePopup} onClose={() => setShowVoicePopup(false)} onResult={(text, intent) => {
            setVoiceTranscript(text);
            void sendVoiceQuery(text);
        }}/>

    </div>);
}
