"use client";
import React, { useEffect, useState, useCallback, useMemo, useRef } from 'react';
import { MapContainer, TileLayer, Marker, Popup, Tooltip, useMap, GeoJSON } from 'react-leaflet';
import MarkerClusterGroup from 'react-leaflet-cluster';
import 'leaflet/dist/leaflet.css';
import L from 'leaflet';
import { renderToStaticMarkup } from 'react-dom/server';
import { createPortal } from 'react-dom';
import { MapPin as MapPinIcon, Navigation, Wifi, ParkingCircle, Bath, Accessibility, BookOpen, Atom, Leaf, Coffee, GraduationCap, Globe, ShoppingCart, Store, Clock, type LucideIcon } from 'lucide-react';
import { toast } from "@/src/lib/toast";
import HeatmapLayer from '@/components/map/HeatmapLayer';
import { RoutePolyline } from '@/components/map/RoutePolyline';
import RoutingPanel from '@/components/map/RoutingPanel';
import { MapPopupContent, type NearbyFacility } from '@/components/ui/MapPopupContent';
import { FeaturedPinsLayer, type FeaturedPin } from '@/components/map/FeaturedPinsLayer';
import { getTileAttribution, getTileUrl, MAP_TILE_SUBDOMAINS } from '@/src/lib/map-tiles';
import { PIN_THEMES, getPinTheme } from '@/components/map/pin-themes';
import {
    DONG_NAI_CENTER,
    DONG_NAI_DEFAULT_ZOOM,
    DONG_NAI_FIT_PADDING,
    DONG_NAI_FOCUS_URL,
    DONG_NAI_MAX_BOUNDS,
    DONG_NAI_NEIGHBORS_URL,
} from '@/src/lib/dongnai-geo';
const PIN_GLYPH = `<svg viewBox="0 0 24 24" class="absolute inset-0 w-6 h-6"><path fill="currentColor" d="M12 2.5C8.17 2.5 5 5.67 5 9.5 5 14.85 11.25 20.15 11.53 20.46a1 1 0 001.46-.01C12.75 20.15 19 14.85 19 9.5 19 5.67 15.83 2.5 12 2.5zm0 13.5a5.5 5.5 0 110-11 5.5 5.5 0 010 11z"/></svg>`;
const renderIconToHtml = (Component: any, className: string = 'w-3 h-3'): string => {
    if (!Component)
        return '';
    const Resolved = (Component && Component.default) ? Component.default : Component;
    try {
        return renderToStaticMarkup(React.createElement(Resolved, { className }));
    }
    catch (e) {
        return '';
    }
};
const _divIconCache = new Map<string, ReturnType<typeof L.divIcon>>();
const getIconForCategory = (categoryName: string) => {
    const cat = (categoryName || '').toLowerCase();
    const key = cat || '_default';
    const cached = _divIconCache.get(key);
    if (cached)
        return cached;
    // Một nguồn duy nhất: components/map/pin-themes.ts (§44).
    const theme = getPinTheme(cat);
    const RawIcon = theme.icon || MapPinIcon;
    const color = theme.color || 'text-muted-foreground';
    const iconSvg = renderIconToHtml(RawIcon, 'w-3 h-3');
    const html = `<div class="${color} relative flex items-center justify-center" style="width:28px;height:28px">${PIN_GLYPH}<span class="relative text-white flex items-center justify-center w-3 h-3">${iconSvg}</span></div>`;
    const icon = L.divIcon({
        className: 'edumap-poi-marker shadow',
        html,
        iconSize: [28, 28],
        iconAnchor: [14, 29],
        popupAnchor: [0, -36],
    });
    _divIconCache.set(key, icon);
    return icon;
};
// Lấy đúng icon/màu từ pin-themes (§44) để popup khớp với marker.
const facilityIcons: Record<string, React.ComponentType<{ className?: string }>> =
    Object.fromEntries(
        Object.entries(PIN_THEMES).map(([key, theme]) => [key, theme.icon]),
    );
const facilityIconFor = (category?: string) => facilityIcons[category?.toLowerCase() ?? ''] ?? MapPinIcon;
const amenityIcons: Record<string, LucideIcon> = {
    wifi: Wifi,
    parking: ParkingCircle,
    toilets: Bath,
    wheelchair: Accessibility,
    hours: Clock,
};
const amenityIconFor = (key: string): LucideIcon => amenityIcons[key] ?? MapPinIcon;
function OriginMarker({ position }: {
    position: [
        number,
        number
    ];
}) {
    const map = useMap();
    useEffect(() => {
        const iconSvg = renderIconToHtml(Navigation, 'w-3 h-3 text-foreground') ||
            '<svg viewBox="0 0 24 24" class="w-3 h-3 text-foreground" fill="none" stroke="currentColor" stroke-width="2"><polygon points="3 11 22 2 13 21 11 13 3 11"/></svg>';
        const icon = L.divIcon({
            className: 'custom-origin-marker',
            html: `<div class="w-6 h-6 bg-accent border-3 border-border rounded-full shadow-lg flex items-center justify-center">${iconSvg}</div>`,
            iconSize: [24, 24],
            iconAnchor: [12, 24],
        });
        const marker = L.marker(position, { icon }).addTo(map);
        return () => { map.removeLayer(marker); };
    }, [map, position]);
    return null;
}
function DestinationMarker({ position }: {
    position: [
        number,
        number
    ];
}) {
    const map = useMap();
    useEffect(() => {
        const iconSvg = renderIconToHtml(MapPinIcon, 'w-3 h-3 text-foreground') ||
            '<svg viewBox="0 0 24 24" class="w-3 h-3 text-foreground" fill="none" stroke="currentColor" stroke-width="2"><path d="M20 10c0 6-8 12-8 12s-8-6-8-12a8 8 0 0 1 16 0Z"/><circle cx="12" cy="10" r="3"/></svg>';
        const icon = L.divIcon({
            className: 'custom-dest-marker',
            html: `<div class="w-6 h-6 bg-destructive border-3 border-border rounded-full shadow-lg flex items-center justify-center">${iconSvg}</div>`,
            iconSize: [24, 24],
            iconAnchor: [12, 24],
        });
        const marker = L.marker(position, { icon }).addTo(map);
        return () => { map.removeLayer(marker); };
    }, [map, position]);
    return null;
}
/**
 * Trước đây cứ chọn một ghim là `flyTo(..., 16)` — bản đồ nhảy zoom 16 mỗi lần
 * bấm, rất khó chịu khi đang xem tổng quan. Click chỉ nên mở popup tại chỗ.
 * Chỉ **pan** khi điểm đang nằm ngoài khung nhìn hiện tại (popup sẽ mở ngoài
 * màn hình), và giữ nguyên mức zoom người dùng đang xem.
 */
/**
 * "Gần đây" của một ghim — tính **tại chỗ** từ danh sách điểm đang vẽ.
 *
 * Trước đây popup nhận `showNearby={p.id === selectedPoint?.id}` và
 * `nearbyPoints` từ page. Popup mở ngay khi bấm ghim còn `selectedPoint` chỉ
 * cập nhật ở render sau, nên `showNearby` luôn `false` và khối tiện ích biến mất
 * khỏi popup (ảnh chủ repo 2026-12-09). Tính trực tiếp ở đây thì không phụ thuộc
 * thứ tự state: mọi popup đều có danh sách gần nó.
 */
function nearestTo(center: any, all: any[], iconFor: (c?: string) => React.ComponentType<{ className?: string }>, limit = 4): NearbyFacility[] {
    const lat = Number(center?.lat);
    const lng = Number(center?.lng);
    if (!Number.isFinite(lat) || !Number.isFinite(lng) || !Array.isArray(all))
        return [];
    const toRad = (v: number) => (v * Math.PI) / 180;
    const out: Array<{ d: number; item: NearbyFacility }> = [];
    for (const row of all) {
        if (!row || row.id === center.id)
            continue;
        const rlat = Number(row.lat);
        const rlng = Number(row.lng);
        if (!Number.isFinite(rlat) || !Number.isFinite(rlng))
            continue;
        const dLat = toRad(rlat - lat);
        const dLng = toRad(rlng - lng);
        const a = Math.sin(dLat / 2) ** 2 + Math.cos(toRad(lat)) * Math.cos(toRad(rlat)) * Math.sin(dLng / 2) ** 2;
        const meters = 2 * 6371000 * Math.asin(Math.min(1, Math.sqrt(a)));
        if (meters > 1500)
            continue;
        out.push({
            d: meters,
            item: { id: String(row.id), name: String(row.name || ""), category: String(row.category || ""), lat: rlat, lng: rlng, icon: iconFor(row.category) },
        });
    }
    return out.sort((x, y) => x.d - y.d).slice(0, limit).map((x) => x.item);
}

function MapController({ selectedPoint }: {
    selectedPoint: any;
}) {
    const map = useMap();
    useEffect(() => {
        if (!selectedPoint || selectedPoint.lat == null || selectedPoint.lng == null)
            return;
        const lat = Number(selectedPoint.lat);
        const lng = Number(selectedPoint.lng);
        if (!Number.isFinite(lat) || !Number.isFinite(lng))
            return;
        const point = L.latLng(lat, lng);
        // `padding` chừa chỗ cho panel Map Hub bên phải.
        if (map.getBounds().pad(-0.12).contains(point))
            return;
        (map as any).__edumapProgrammaticFly = true;
        map.panTo(point, { animate: true, duration: 0.4 });
    }, [selectedPoint, map]);
    return null;
}
function debounce<T extends (...args: any[]) => void>(fn: T, ms: number) {
    let timer: any;
    const debounced = (...args: any[]) => {
        timer = clearTimeout(timer);
        timer = setTimeout(() => fn(...args), ms);
    };
    debounced.cancel = () => { if (timer)
        clearTimeout(timer); };
    return debounced as typeof debounced & {
        cancel: () => void;
    };
}
function MapEvents({ onBoundsChange }: {
    onBoundsChange?: (bounds: any) => void;
}) {
    const map = useMap();
    useEffect(() => {
        if (!onBoundsChange)
            return;
        let cancelled = false;
        let initialFired = false;
        const fire = () => {
            if ((map as any).__edumapProgrammaticFly) {
                (map as any).__edumapProgrammaticFly = false;
                return;
            }
            const b = map.getBounds();
            if (cancelled)
                return;
            onBoundsChange({
                minLat: b.getSouth(),
                maxLat: b.getNorth(),
                minLng: b.getWest(),
                maxLng: b.getEast(),
            });
        };
        const onReady = () => { if (!initialFired) {
            initialFired = true;
            fire();
        } };
        map.whenReady(onReady);
        const debounced = debounce(fire, 400);
        map.on('moveend', debounced);
        const resetFlag = () => { (map as any).__edumapProgrammaticFly = false; };
        map.on('mousedown touchstart wheel', resetFlag);
        return () => {
            cancelled = true;
            debounced.cancel();
            (map as any).__edumapProgrammaticFly = false;
            map.off('moveend', debounced);
            map.off('mousedown touchstart wheel', resetFlag);
        };
    }, [map, onBoundsChange]);
    return null;
}
function FocusHandler({ target }: {
    target?: {
        lat: number;
        lng: number;
    } | null;
}) {
    const map = useMap();
    const lastFocusRef = useRef<string>("");
    useEffect(() => {
        if (!target)
            return;
        const lat = Number(target.lat);
        const lng = Number(target.lng);
        if (!Number.isFinite(lat) || !Number.isFinite(lng))
            return;
        const key = `${lat},${lng}`;
        if (key === lastFocusRef.current)
            return;
        lastFocusRef.current = key;
        // Focus do tool/URL yêu cầu (không phải click ghim) — chỉ phóng tới 15 nếu
        // người dùng đang xem xa hơn, không bao giờ zoom ra.
        const targetZoom = Math.min(16, Math.max(map.getZoom(), 15));
        map.flyTo([lat, lng], targetZoom, { duration: 0.6 });
    }, [target, map]);
    return null;
}
function MapClickHandler({ onClick }: {
    onClick: (lat: number, lng: number) => void;
}) {
    const map = useMap();
    useEffect(() => {
        const handleMapClick = (e: any) => {
            const target = e.originalEvent?.target;
            if (target && typeof target.closest === 'function') {
                if (target.closest('.leaflet-popup') ||
                    target.closest('.leaflet-popup-tip') ||
                    target.closest('.leaflet-popup-content-wrapper') ||
                    target.closest('.leaflet-popup-content') ||
                    target.closest('.leaflet-marker-icon') ||
                    target.closest('.marker-cluster') ||
                    target.closest('.edumap-pin') ||
                    target.closest('.edumap-cluster-marker') ||
                    target.closest('.leaflet-tooltip') ||
                    target.closest('.leaflet-control') ||
                    target.closest('.leaflet-popup-pane')) {
                    return;
                }
            }
            const lat = e.latlng.lat;
            const lng = e.latlng.lng;
            onClick(lat, lng);
        };
        map.on('click', handleMapClick);
        return () => { map.off('click', handleMapClick); };
    }, [map, onClick]);
    return null;
}

/**
 * Vẽ ranh giới "Thành phố Đồng Nai" đậm, các tỉnh lân cận mờ + nhãn tên tỉnh.
 *
 * Mục đích: người dùng thấy ngay đâu là Đồng Nai và khu vực xung quanh, thay vì
 * một mặt phẳng các ghim lẫn lộn giữa nhiều tỉnh. Hai lớp nằm dưới ghim (pane
 * `overlayPane` mặc định của GeoJSON luôn thấp hơn marker).
 */
function DongNaiBoundaryLayer() {
    const [focus, setFocus] = useState<any>(null);
    const [neighbors, setNeighbors] = useState<any>(null);

    useEffect(() => {
        let cancelled = false;
        void Promise.all([
            fetch(DONG_NAI_FOCUS_URL).then((r) => (r.ok ? r.json() : null)).catch(() => null),
            fetch(DONG_NAI_NEIGHBORS_URL).then((r) => (r.ok ? r.json() : null)).catch(() => null),
        ]).then(([f, n]) => {
            if (cancelled)
                return;
            setFocus(f);
            setNeighbors(n);
        });
        return () => { cancelled = true; };
    }, []);

    if (!focus && !neighbors)
        return null;

    return (<>
      {neighbors && (<GeoJSON key="dn-neighbors" data={neighbors} interactive={false} style={(feature: any) => {
                const name = feature?.properties?.name || '';
                return {
                    color: '#94a3b8',
                    weight: 1,
                    opacity: 0.55,
                    fillColor: '#94a3b8',
                    fillOpacity: 0.04,
                    dashArray: '4 3',
                    className: `dn-neighbor-${name.replace(/\s+/g, '-')}`,
                };
            }} onEachFeature={(feature: any, layer: L.Layer) => {
                const name = feature?.properties?.name || '';
                (layer as any).bindTooltip(name, {
                    permanent: true,
                    direction: 'center',
                    className: 'dn-neighbor-label',
                });
            }}/>)}

      {focus && (<GeoJSON key="dn-focus" data={focus} interactive={false} style={{
                color: '#0f766e',
                weight: 2.5,
                opacity: 0.95,
                fillColor: '#14b8a6',
                fillOpacity: 0.06,
            }} onEachFeature={(feature: any, layer: L.Layer) => {
                const name = feature?.properties?.name || 'Thành phố Đồng Nai';
                (layer as any).bindTooltip(name, {
                    permanent: true,
                    direction: 'center',
                    className: 'dn-focus-label',
                });
            }}/>)}
    </>);
}
interface InteractiveMapProps {
    points?: any[];
    selectedPoint?: any | null;
    onSelectPoint?: (point: any) => void;
    onMapClick?: (lat: number, lng: number) => void;
    showHeatmap?: boolean;
    onBoundsChange?: (bounds: {
        minLat: number;
        maxLat: number;
        minLng: number;
        maxLng: number;
    }) => void;
    apiBaseUrl?: string;
    nearbyPoints?: any[];
    featuredPins?: FeaturedPin[];
    onFeaturedPinClick?: (pin: FeaturedPin) => void;
    overlay?: React.ReactNode;
    activeToolId?: string | null;
    visiblePinCategories?: Set<string>;
    hiddenPinCategories?: Set<string> | null;
    menuSlot?: HTMLElement | null;
    menuTab?: string | null;
    onDirectionsOpen?: () => void;
    directionsTarget?: {
        lat: number;
        lng: number;
    } | null;
    focusTarget?: {
        lat: number;
        lng: number;
    } | null;
    /** Vẽ ranh giới Đồng Nai + tỉnh lân cận (mặc định bật). */
    showDongNaiBoundary?: boolean;
    /** Khoá bản đồ trong vùng Đồng Nai (mặc định bật). */
    lockToDongNai?: boolean;
}
export default function InteractiveMap({ points = [], selectedPoint = null, onSelectPoint = () => { }, onMapClick = () => { }, showHeatmap = false, onBoundsChange, apiBaseUrl = '/api', nearbyPoints = [], featuredPins = [], onFeaturedPinClick, overlay = null, activeToolId = null, visiblePinCategories, hiddenPinCategories: hiddenPinCategoriesProp = null, menuSlot = null, menuTab = null, onDirectionsOpen, directionsTarget = null, focusTarget = null, showDongNaiBoundary = true, lockToDongNai = true, }: InteractiveMapProps) {
    const defaultCenter: [
        number,
        number
    ] = DONG_NAI_CENTER;
    const [origin, setOrigin] = useState<{
        lat: number;
        lng: number;
    } | null>(null);
    const [destination, setDestination] = useState<{
        lat: number;
        lng: number;
    } | null>(null);
    const [routeGeometry, setRouteGeometry] = useState<any>(null);
    const [routeInfo, setRouteInfo] = useState<{
        // `undefined` khi router không trả (fallback thiếu số liệu) — panel ẩn
        // dòng tương ứng thay vì in "NaN".
        duration?: number;
        distance?: number;
        segments?: Array<{
            name: string;
            duration: number;
            distance: number;
            congestionLevel?: number;
        }>;
        floodWarnings?: Array<{
            name: string;
            riskLevel: string;
        }>;
        avoidedFloodZones?: Array<{
            name: string;
            riskLevel: string;
        }>;
        trafficAnalysis?: {
            totalDelay: number;
            congestionSummary: {
                free: number;
                light: number;
                moderate: number;
                heavy: number;
            };
            segments: Array<{
                roadName: string;
                roadType: string;
                congestionLevel: number;
                congestionLabel: string;
                congestionColor: string;
                estimatedSpeed: number;
                freeFlowSpeed: number;
            }>;
        };
    } | null>(null);
    const [isLoadingRoute, setIsLoadingRoute] = useState(false);
    const [routingMode, setRoutingMode] = useState<'idle' | 'setting_origin' | 'setting_destination'>('idle');
    const [safeRoutes, setSafeRoutes] = useState<any[] | null>(null);
    const [routeExplanation, setRouteExplanation] = useState<string | null>(null);
    const [isSafeRouteLoading, setIsSafeRouteLoading] = useState(false);
    const [selectedSafeRoute, setSelectedSafeRoute] = useState<{
        geometry: any;
        duration: number;
        distance: number;
        safetyScore: number;
        floodWarnings?: Array<{
            name: string;
            riskLevel: string;
        }>;
        trafficAnalysis?: any;
    } | null>(null);
    const ROUTE_STORAGE_KEY = 'edumap_saved_routes';
    const [savedRoutes, setSavedRoutes] = useState<Array<{
        id: string;
        origin: {
            lat: number;
            lng: number;
        };
        destination: {
            lat: number;
            lng: number;
        };
        geometry: any;
        info: {
            duration?: number;
            distance?: number;
        };
        saved_at: string;
    }>>([]);
    useEffect(() => {
        try {
            const stored = localStorage.getItem(ROUTE_STORAGE_KEY);
            if (stored) {
                const parsed = JSON.parse(stored);
                if (Array.isArray(parsed)) {
                    setSavedRoutes(parsed);
                    if (parsed.length > 0 && !routeGeometry) {
                        const last = parsed[0];
                        setOrigin(last.origin);
                        setDestination(last.destination);
                        setRouteGeometry(last.geometry);
                        setRouteInfo({
                            duration: last.info.duration,
                            distance: last.info.distance,
                            segments: [],
                            floodWarnings: [],
                            avoidedFloodZones: [],
                            trafficAnalysis: undefined,
                        });
                    }
                }
            }
        }
        catch (e) {
            console.warn('Failed to load saved routes from localStorage', e);
        }
    }, []);
    useEffect(() => {
        if (origin && destination && routeGeometry && routeInfo) {
            const route = {
                id: Date.now().toString(),
                origin,
                destination,
                geometry: routeGeometry,
                info: { duration: routeInfo.duration, distance: routeInfo.distance },
                saved_at: new Date().toISOString(),
            };
            setSavedRoutes(prev => {
                const isDup = prev.some(r => r.origin.lat === origin.lat && r.origin.lng === origin.lng &&
                    r.destination.lat === destination.lat && r.destination.lng === destination.lng);
                if (isDup)
                    return prev;
                const updated = [route, ...prev].slice(0, 10);
                try {
                    localStorage.setItem(ROUTE_STORAGE_KEY, JSON.stringify(updated));
                }
                catch (e) {
                    console.warn('Failed to save route to localStorage', e);
                }
                return updated;
            });
        }
    }, [routeGeometry, origin, destination, routeInfo]);
    const handleMapClick = useCallback((lat: number, lng: number) => {
        if (routingMode === 'setting_origin') {
            setOrigin({ lat, lng });
            setRoutingMode('setting_destination');
        }
        else if (routingMode === 'setting_destination') {
            setDestination({ lat, lng });
            setRoutingMode('idle');
        }
        else {
            onMapClick(lat, lng);
        }
    }, [routingMode, onMapClick]);
    const hiddenPinCategories = useMemo(() => hiddenPinCategoriesProp ?? new Set<string>(), [hiddenPinCategoriesProp]);
    const heatmapPoints = useMemo(() => points
        .filter(p => Number.isFinite(Number(p.lat)) && Number.isFinite(Number(p.lng)))
        .map(p => ({ lat: Number(p.lat), lng: Number(p.lng), intensity: 0.8 })), [points]);
    const fetchRoute = useCallback(async (originPoint: {
        lat: number;
        lng: number;
    }, destPoint: {
        lat: number;
        lng: number;
    }, options?: {
        avoidFlood?: boolean;
        avoidTraffic?: boolean;
    }) => {
        setIsLoadingRoute(true);
        try {
            const params = new URLSearchParams({
                lng1: originPoint.lng.toString(),
                lat1: originPoint.lat.toString(),
                lng2: destPoint.lng.toString(),
                lat2: destPoint.lat.toString(),
                alternatives: 'true',
                steps: 'true',
                overview: 'full',
                avoidFlood: (options?.avoidFlood === true).toString(),
                avoidTraffic: (options?.avoidTraffic === true).toString(),
            });
            const response = await fetch(`${apiBaseUrl}/map/routing/route?${params}`);
            const data = await response.json();
            const payload = (data?.data ?? data) as any;
            if (payload.routes?.length > 0) {
                const bestRoute = payload.routes[0];
                // Chấp nhận cả 2 shape: OSRM (`distance` mét + `duration` giây) và
                // fallback haversine cũ (`distance_km`). Trước đây chỉ đọc
                // `distance`/`duration` nên nhánh fallback cho ra `undefined` →
                // "NaN km", "NaN NaN phút".
                const km = Number(bestRoute.distance_km);
                const meters = Number(bestRoute.distance);
                const secs = Number(bestRoute.duration);
                const distance = Number.isFinite(meters)
                    ? meters
                    : Number.isFinite(km)
                        ? km * 1000
                        : undefined;
                // Không có `duration` (fallback) → ước tính 30 km/h, đánh dấu ước tính.
                const duration = Number.isFinite(secs)
                    ? secs
                    : distance !== undefined
                        ? Math.round((distance / 1000 / 30) * 3600)
                        : undefined;
                setRouteGeometry(bestRoute.geometry);
                setRouteInfo({
                    duration,
                    distance,
                    segments: payload.segments || [],
                    floodWarnings: payload.floodWarnings || [],
                    avoidedFloodZones: payload.avoidedFloodZones || [],
                    trafficAnalysis: payload.trafficAnalysis || null,
                });
            }
            else {
                throw new Error(data.message || 'Không tìm thấy lộ trình');
            }
        }
        catch (error) {
            console.error('Routing error:', error);
            toast.error('Không thể tính lộ trình: ' +
                (error instanceof Error ? error.message : 'Lỗi không xác định'));
            setRouteGeometry(null);
            setRouteInfo(null);
        }
        finally {
            setIsLoadingRoute(false);
        }
    }, [apiBaseUrl]);
    const fetchSafeRoute = useCallback(async (originPoint: {
        lat: number;
        lng: number;
    }, destPoint: {
        lat: number;
        lng: number;
    }, options?: {
        avoidFlood?: boolean;
        avoidTraffic?: boolean;
        safetyWeight?: number;
    }) => {
        setIsSafeRouteLoading(true);
        setRouteGeometry(null);
        setRouteInfo(null);
        setSafeRoutes(null);
        setRouteExplanation(null);
        try {
            const params = new URLSearchParams({
                lng1: originPoint.lng.toString(),
                lat1: originPoint.lat.toString(),
                lng2: destPoint.lng.toString(),
                lat2: destPoint.lat.toString(),
                avoidFlood: (options?.avoidFlood ?? true).toString(),
                avoidTraffic: (options?.avoidTraffic ?? true).toString(),
                safetyWeight: String(options?.safetyWeight ?? 0.3),
            });
            const response = await fetch(`${apiBaseUrl}/map/safe-route?${params}`);
            const data = await response.json();
            const payload = (data?.data ?? data) as any;
            if (payload.routes?.length > 0) {
                setSafeRoutes(payload.routes);
                try {
                    const explainRes = await fetch(`${apiBaseUrl}/ai/route/explain`, {
                        method: 'POST',
                        headers: { 'Content-Type': 'application/json' },
                        body: JSON.stringify({
                            routes: payload.routes.map((r: any) => ({
                                safetyScore: r.safetyScore,
                                safetyFactors: r.safetyFactors,
                                distance: r.distance,
                                duration: r.duration,
                                explanation: r.explanation || '',
                                isPrimary: r.isPrimary,
                                estimated: payload.estimated,
                                floodWarnings: r.floodWarnings || [],
                                trafficAnalysis: r.trafficAnalysis || null,
                            })),
                            preferences: {
                                avoidFlood: options?.avoidFlood ?? true,
                                avoidTraffic: options?.avoidTraffic ?? true,
                                safetyWeight: options?.safetyWeight ?? 0.3,
                            },
                            origin: { lng: originPoint.lng, lat: originPoint.lat },
                            destination: { lng: destPoint.lng, lat: destPoint.lat },
                            provider: payload.provider,
                        }),
                    });
                    if (explainRes.ok) {
                        const explainData = await explainRes.json();
                        const explainPayload = (explainData?.data ?? explainData) as any;
                        setRouteExplanation(explainPayload.explanation ||
                            explainPayload.reason ||
                            'Không có giải thích chi tiết.');
                    }
                }
                catch (e) {
                    console.error('Route explain API error:', e);
                    setRouteExplanation('AI đang không khả dụng. Vui lòng thử lại sau.');
                }
                const primaryRoute = payload.routes[0];
                if (primaryRoute?.geometry) {
                    setRouteGeometry(primaryRoute.geometry);
                    setRouteInfo({
                        duration: primaryRoute.duration || 0,
                        distance: primaryRoute.distance || 0,
                        segments: [],
                        floodWarnings: (primaryRoute.floodWarnings || []).map((fw: any) => ({ name: fw.name, riskLevel: fw.riskLevel })),
                        avoidedFloodZones: [],
                        trafficAnalysis: primaryRoute.trafficAnalysis
                            ? {
                                totalDelay: primaryRoute.trafficAnalysis.totalDelay,
                                congestionSummary: primaryRoute.trafficAnalysis.congestionSummary,
                                segments: [],
                            }
                            : undefined,
                    });
                }
            }
            else {
                throw new Error(data.message || 'Không tìm thấy lộ trình an toàn');
            }
        }
        catch (error) {
            console.error('SafeRoute error:', error);
            toast.error('Không thể tính lộ trình an toàn: ' +
                (error instanceof Error ? error.message : 'Lỗi không xác định'));
            setSafeRoutes(null);
            setRouteExplanation(null);
        }
        finally {
            setIsSafeRouteLoading(false);
        }
    }, [apiBaseUrl]);
    const handleSelectSafeRoute = useCallback((route: {
        geometry: any;
        safetyScore: number;
        safetyFactors: {
            distanceScore: number;
            durationScore: number;
            floodRisk: number;
            trafficRisk: number;
        };
        distance: number;
        duration: number;
        explanation: string;
        isPrimary: boolean;
        estimated: boolean;
        floodWarnings?: Array<{
            name: string;
            riskLevel: string;
        }>;
        trafficAnalysis?: any;
    }) => {
        const geom = typeof route.geometry === 'string' ? JSON.parse(route.geometry) : route.geometry;
        setSelectedSafeRoute({
            geometry: geom,
            duration: route.duration,
            distance: route.distance,
            safetyScore: route.safetyScore,
            floodWarnings: route.floodWarnings,
            trafficAnalysis: route.trafficAnalysis,
        });
        setRouteGeometry(geom);
        setRouteInfo({
            duration: route.duration,
            distance: route.distance,
            segments: [],
            floodWarnings: (route.floodWarnings || []).map((fw: any) => ({ name: fw.name, riskLevel: fw.riskLevel })),
            avoidedFloodZones: [],
            trafficAnalysis: route.trafficAnalysis
                ? {
                    totalDelay: route.trafficAnalysis.totalDelay,
                    congestionSummary: route.trafficAnalysis.congestionSummary,
                    segments: [],
                }
                : undefined,
        });
        toast.success('Đã áp dụng lộ trình an toàn lên bản đồ.');
    }, []);
    const clearRoute = useCallback(() => {
        setOrigin(null);
        setDestination(null);
        setRouteGeometry(null);
        setRouteInfo(null);
        setSafeRoutes(null);
        setRouteExplanation(null);
        setSelectedSafeRoute(null);
        setRoutingMode('idle');
    }, []);
    const loadRoute = useCallback((route: any) => {
        setOrigin(route.origin);
        setDestination(route.destination);
        setRouteGeometry(route.geometry);
        setRouteInfo({
            duration: route.info.duration,
            distance: route.info.distance,
            segments: [],
            floodWarnings: [],
            avoidedFloodZones: [],
            trafficAnalysis: undefined,
        });
        setRoutingMode('idle');
    }, []);
    const deleteSavedRoute = useCallback((id: string) => {
        setSavedRoutes(prev => {
            const updated = prev.filter(r => r.id !== id);
            try {
                localStorage.setItem(ROUTE_STORAGE_KEY, JSON.stringify(updated));
            }
            catch (e) {
                console.warn('Failed to update localStorage', e);
            }
            return updated;
        });
    }, []);
    const saveCurrentRoute = useCallback(() => {
        if (origin && destination && routeGeometry && routeInfo) {
            const route = {
                id: Date.now().toString(),
                origin,
                destination,
                geometry: routeGeometry,
                info: { duration: routeInfo.duration, distance: routeInfo.distance },
                saved_at: new Date().toISOString(),
            };
            setSavedRoutes(prev => {
                const filtered = prev.filter(r => !(r.origin.lat === origin.lat && r.origin.lng === origin.lng &&
                    r.destination.lat === destination.lat && r.destination.lng === destination.lng));
                const updated = [route, ...filtered].slice(0, 10);
                try {
                    localStorage.setItem(ROUTE_STORAGE_KEY, JSON.stringify(updated));
                }
                catch (e) {
                    console.warn('Failed to save route to localStorage', e);
                }
                return updated;
            });
        }
    }, [origin, destination, routeGeometry, routeInfo]);
    const swapLocations = useCallback(() => {
        const temp = origin;
        setOrigin(destination);
        setDestination(temp);
        if (routeGeometry) {
            if (origin && destination) {
                fetchRoute(destination, origin);
            }
        }
    }, [origin, destination, routeGeometry, fetchRoute]);
    const setOriginPoint = useCallback((lat: number, lng: number) => {
        setOrigin({ lat, lng });
        if (routingMode === 'setting_origin') {
            setRoutingMode('setting_destination');
        }
    }, [routingMode]);
    const setDestinationPoint = useCallback((lat: number, lng: number) => {
        setDestination({ lat, lng });
        if (routingMode === 'setting_destination') {
            setRoutingMode('idle');
        }
    }, [routingMode]);
    const startRouting = useCallback((mode: 'setting_origin' | 'setting_destination') => {
        setRoutingMode(mode);
    }, []);
    const routeToPoi = useCallback((p: any) => {
        const lat = Number(p.lat);
        const lng = Number(p.lng);
        if (!Number.isFinite(lat) || !Number.isFinite(lng))
            return;
        const dest = { lat, lng };
        onDirectionsOpen?.();
        const start = (o: {
            lat: number;
            lng: number;
        }) => {
            setOrigin(o);
            setDestination(dest);
            setRoutingMode('idle');
            void fetchRoute(o, dest);
        };
        if (typeof navigator !== 'undefined' && navigator.geolocation) {
            navigator.geolocation.getCurrentPosition((pos) => start({ lat: pos.coords.latitude, lng: pos.coords.longitude }), () => start({ lat: defaultCenter[0], lng: defaultCenter[1] }), { enableHighAccuracy: true, timeout: 4000, maximumAge: 10000 });
        }
        else {
            start({ lat: defaultCenter[0], lng: defaultCenter[1] });
        }
    }, [fetchRoute, defaultCenter, onDirectionsOpen]);
    const handledDirectionsTarget = useRef<string | null>(null);
    useEffect(() => {
        if (!directionsTarget)
            return;
        const key = `${directionsTarget.lat},${directionsTarget.lng}`;
        if (handledDirectionsTarget.current === key)
            return;
        handledDirectionsTarget.current = key;
        routeToPoi(directionsTarget);
    }, [directionsTarget, routeToPoi]);
    const routingActive = routingMode !== 'idle' || !!origin || !!destination || !!routeGeometry;
    const routingVisible = routingActive || menuTab === 'directions';
    const standaloneMode = !menuSlot && menuTab === null;
    const routingPanel = (<RoutingPanel embedded={!!menuSlot} onGetRoute={fetchRoute} onGetSafeRoute={fetchSafeRoute} onSelectSafeRoute={handleSelectSafeRoute} onClearRoute={() => { clearRoute(); setSelectedSafeRoute(null); }} routeInfo={routeInfo} safeRoutes={safeRoutes} routeExplanation={routeExplanation} isLoading={isLoadingRoute} isSafeRouteLoading={isSafeRouteLoading} origin={origin} destination={destination} onSetOrigin={setOriginPoint} onSetDestination={setDestinationPoint} onSwap={swapLocations} onSaveRoute={saveCurrentRoute} savedRoutes={savedRoutes} onLoadRoute={loadRoute} onDeleteRoute={deleteSavedRoute} onSelectOnMap={(mode) => setRoutingMode(mode)}/>);
    return (<div className="w-full h-full relative">
      
      {menuSlot && routingVisible ? createPortal(routingPanel, menuSlot) : null}
      {standaloneMode && routingVisible ? routingPanel : null}
      {standaloneMode && !routingVisible ? (<button onClick={() => startRouting('setting_origin')} className="fixed top-4 right-4 z-nav bg-primary text-primary-foreground px-4 py-2 rounded-lg shadow-lg hover:bg-primary/80 transition-colors flex items-center gap-2">
          <Navigation className="w-4 h-4"/>
          Chỉ đường
        </button>) : null}

      
      <MapContainer center={defaultCenter} zoom={DONG_NAI_DEFAULT_ZOOM} maxBounds={lockToDongNai ? DONG_NAI_MAX_BOUNDS : undefined} maxBoundsViscosity={lockToDongNai ? 0.85 : 0} minZoom={lockToDongNai ? 9 : 3} zoomControl={false} style={{ height: '100%', width: '100%' }} className="z-base">
        <TileLayer url={getTileUrl()} attribution={getTileAttribution()} subdomains={MAP_TILE_SUBDOMAINS} />

        {showDongNaiBoundary && <DongNaiBoundaryLayer/>}

        {routeGeometry && safeRoutes && safeRoutes.length > 1
            ? safeRoutes.map((route, idx) => {
                const isPrimary = route.isPrimary;
                const geom = typeof route.geometry === 'string' ? JSON.parse(route.geometry) : route.geometry;
                const colors: string[] = ['#3b82f6', '#ef4444', '#eab308', '#22c55e', '#a855f7'];
                const color = isPrimary ? colors[0] : colors[(idx + 1) % (colors.length - 1)] || colors[1];
                const weight = isPrimary ? 6 : 3;
                const opacity = isPrimary ? 0.9 : 0.5;
                return <RoutePolyline key={`saferoute-${idx}`} geometry={geom} color={color} weight={weight} opacity={opacity}/>;
            })
            : routeGeometry && <RoutePolyline geometry={routeGeometry}/>}

        {showHeatmap ? (<HeatmapLayer points={heatmapPoints}/>) : (<MarkerClusterGroup chunkedLoading>
            {points
                .filter(p => Number.isFinite(Number(p.lat)) && Number.isFinite(Number(p.lng)))
                .map((p) => {
                const lat = Number(p.lat);
                const lng = Number(p.lng);
                return (<Marker key={`${p.id}-${Number(p.lat).toFixed(6)}-${Number(p.lng).toFixed(6)}`} position={[lat, lng]} icon={getIconForCategory(p.category)} eventHandlers={{
                        click: () => onSelectPoint(p)
                    }}>
                    <Tooltip direction="top" offset={[0, -30]} opacity={1}>
                      <span className="font-bold text-xs">{p.name}</span>
                    </Tooltip>
                    <Popup>
                      <MapPopupContent title={p.name} address={p.address} description={p.description} photos={p.photos} sourceUrl={p.source_url} amenities={p.amenities} showNearby={true} nearbyPoints={nearestTo(p, points, facilityIconFor)} facilityIcons={facilityIcons} onRouteNearby={(f) => {
                        const lat = f.lat;
                        const lng = f.lng;
                        if (!Number.isFinite(lat) || !Number.isFinite(lng))
                            return;
                        routeToPoi({ lat, lng, name: f.name });
                    }} onRouteHere={() => routeToPoi(p)} showVerified={true} poiId={p.id}/>
                    </Popup>
                  </Marker>);
            })}
          </MarkerClusterGroup>)}

        {featuredPins.length > 0 && (<FeaturedPinsLayer pins={featuredPins} visible={true} visibleCategories={visiblePinCategories} hiddenCategories={hiddenPinCategories} onPinClick={onFeaturedPinClick}/>)}
        {origin && <OriginMarker position={[origin.lat, origin.lng]}/>}
        {destination && <DestinationMarker position={[destination.lat, destination.lng]}/>}

        {overlay}

        <MapController selectedPoint={selectedPoint}/>
        <FocusHandler target={focusTarget}/>
        <MapEvents onBoundsChange={onBoundsChange}/>
        <MapClickHandler onClick={handleMapClick}/>
      </MapContainer>
    </div>);
}
