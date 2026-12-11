"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { useState, useCallback, useEffect, useMemo, useRef } from "react";
import { CloudRain, MapPin, RefreshCw, AlertCircle, Info, } from "lucide-react";
import { toast } from "@/src/lib/toast";
import { logger } from "@/src/lib/logger";
import { fetchWithRetry } from "@/src/lib/fetch-with-retry";
import { unwrapApiResponse } from "@/src/lib/api-utils";
import { GeoJSON, Marker, Popup, Tooltip, useMap, } from "react-leaflet";
import L from "leaflet";
import { createPinIcon } from "../PinTheme";
import type { ToolPanelProps, ToolOverlayProps } from "./types";
const DEFAULT_CENTER = { lat: 10.9525, lng: 106.8778 };
const DEFAULT_BBOX = { minLat: 10.75, maxLat: 11.20, minLng: 106.60, maxLng: 107.20 };
function clampBboxValue(raw: string, min: number, max: number, fallback: number): number {
    const parsed = parseFloat(raw);
    if (!Number.isFinite(parsed))
        return fallback;
    return Math.min(max, Math.max(min, parsed));
}
const CATEGORY_OPTIONS = [
    { label: "Tất cả", value: "" },
    { label: "Trường Đại học", value: "university" },
    { label: "Trường THPT", value: "school" },
    { label: "Thư viện", value: "library" },
    { label: "Wifi miễn phí", value: "wifi_hotspot" },
    { label: "Lab STEM", value: "lab" },
    { label: "Không gian học tập", value: "study_space" },
];
function formatPct(v: number): string {
    return `${Number(v).toFixed(1)}%`;
}
function riskLabelColor(score: number): string {
    if (score >= 0.75)
        return "#ef4444";
    if (score >= 0.5)
        return "#f59e0b";
    if (score >= 0.3)
        return "#fb923c";
    if (score >= 0.15)
        return "#38bdf8";
    return "#22c57e";
}
export function ClimateGuardianPanel({ viewport, result, onResult, loading, setLoading, error, setError, active, user, }: ToolPanelProps) {
    const [bbox, setBbox] = useState(DEFAULT_BBOX);
    const [dateStr, setDateStr] = useState("");
    const [altCenter, setAltCenter] = useState(DEFAULT_CENTER);
    const [altRadius, setAltRadius] = useState(10);
    const [altCategory, setAltCategory] = useState("");
    const [altResult, setAltResult] = useState<any>(null);
    const [altLoading, setAltLoading] = useState(false);
    const [visibleRiskCount, setVisibleRiskCount] = useState(30);
    const [visibleAltCount, setVisibleAltCount] = useState(30);
    const fetchIdRef = useRef(0);
    const fetchRisk = useCallback(async () => {
        if (!active)
            return;
        setLoading(true);
        setError(null);
        try {
            const params = new URLSearchParams();
            params.set("minLat", String(bbox.minLat));
            params.set("maxLat", String(bbox.maxLat));
            params.set("minLng", String(bbox.minLng));
            params.set("maxLng", String(bbox.maxLng));
            if (dateStr)
                params.set("date", dateStr);
            const res = await fetchWithRetry(`/api/map/climate-risk?${params.toString()}`, { retries: 2 });
            if (!res.ok)
                throw new Error(`HTTP ${res.status}`);
            const json = await res.json();
            const data = unwrapApiResponse<any>(json);
            fetchIdRef.current += 1;
            onResult({ ...data, fetchedAt: fetchIdRef.current, alternatives: altResult });
        }
        catch (err: any) {
            logger.error("Climate risk error", err);
            setError(err?.message || "Không thể tải bản đồ rủi ro khí hậu.");
            toast.error("Tải bản đồ rủi ro thất bại — vui lòng thử lại.");
        }
        finally {
            setLoading(false);
        }
    }, [bbox, dateStr, active, altResult, onResult, setLoading, setError]);
    const fetchAlternatives = useCallback(async () => {
        if (!active)
            return;
        setAltLoading(true);
        try {
            const res = await fetchWithRetry("/api/map/climate/alternatives", {
                method: "POST",
                headers: { "Content-Type": "application/json" },
                body: JSON.stringify({
                    lat: altCenter.lat,
                    lng: altCenter.lng,
                    radiusKm: altRadius,
                    category: altCategory || null,
                }),
                retries: 2,
            });
            if (!res.ok)
                throw new Error(`HTTP ${res.status}`);
            const json = await res.json();
            const data = unwrapApiResponse<any>(json);
            setAltResult(data);
            onResult((prev: any) => ({ ...(prev || {}), alternatives: data }));
        }
        catch (err: any) {
            logger.error("Climate alternatives error", err);
            toast.error("Tải phương án thay thế thất bại.");
        }
        finally {
            setAltLoading(false);
        }
    }, [altCenter, altRadius, altCategory, active, onResult]);
    useEffect(() => {
        if (active && !result)
            fetchRisk();
    }, [active]);
    const riskResult = result || null;
    const meta = useMemo(() => riskResult?.metadata || {}, [riskResult]);
    const riskRanking = useMemo(() => riskResult?.risk_ranking || [], [riskResult]);
    const missingElevation = useMemo(() => {
        const cells = riskResult?.features || [];
        if (!cells.length)
            return false;
        return cells.every((f: any) => (f.properties?.elevation_m ?? null) === null);
    }, [riskResult]);
    const safeAlts = useMemo(() => (altResult?.features || []), [altResult]);
    useEffect(() => {
        setVisibleRiskCount(30);
    }, [bbox.minLat, bbox.maxLat, bbox.minLng, bbox.maxLng, dateStr]);
    useEffect(() => {
        setVisibleAltCount(30);
    }, [altCenter.lat, altCenter.lng, altRadius, altCategory]);
    const visibleRisk = riskRanking.slice(0, visibleRiskCount);
    const visibleAlts = safeAlts.slice(0, visibleAltCount);
    return (<div className="space-y-4">
      <p className="text-xs text-muted-foreground">
        Bản đồ tô màu từng ô lưới theo mức rủi ro khí hậu (ngập lụt + địa hình
        trũng, cộng thêm thời tiết khi có dữ liệu). Chỉ những ô vượt ngưỡng rủi ro
        trên đất liền trong tỉnh mới được vẽ; bấm vào ô để xem chi tiết.
      </p>

      <div className="space-y-3">
        <div>
          <label className="text-sm font-medium text-foreground">Vùng (bounding box)</label>
          <div className="grid grid-cols-2 gap-2 mt-1">
            <input type="number" step="0.001" value={bbox.minLat} onChange={(e) => setBbox({ ...bbox, minLat: clampBboxValue(e.target.value, -90, 90, bbox.minLat) })} className="form-input text-base sm:text-xs" placeholder="minLat"/>
            <input type="number" step="0.001" value={bbox.maxLat} onChange={(e) => setBbox({ ...bbox, maxLat: clampBboxValue(e.target.value, -90, 90, bbox.maxLat) })} className="form-input text-base sm:text-xs" placeholder="maxLat"/>
            <input type="number" step="0.001" value={bbox.minLng} onChange={(e) => setBbox({ ...bbox, minLng: clampBboxValue(e.target.value, -180, 180, bbox.minLng) })} className="form-input text-base sm:text-xs" placeholder="minLng"/>
            <input type="number" step="0.001" value={bbox.maxLng} onChange={(e) => setBbox({ ...bbox, maxLng: clampBboxValue(e.target.value, -180, 180, bbox.maxLng) })} className="form-input text-base sm:text-xs" placeholder="maxLng"/>
          </div>
        </div>

        <div>
          <label className="text-sm font-medium text-foreground">Ngày (tùy chọn)</label>
          <input type="date" value={dateStr} onChange={(e) => setDateStr(e.target.value)} className="form-date mt-1"/>
        </div>

        <button onClick={fetchRisk} disabled={loading} className="w-full flex items-center justify-center gap-2 py-2.5 rounded-lg bg-primary text-primary-foreground font-medium hover:bg-primary/90 disabled:opacity-60">
          {loading ? (<>
              <RefreshCw className="w-4 h-4 animate-spin"/> Đang tính toán…
            </>) : (<>
              <CloudRain className="w-4 h-4"/> Cập nhật bản đồ rủi ro
            </>)}
        </button>
      </div>

      {meta.degraded && (<div className="flex items-start gap-2 p-3 rounded-lg bg-warning/10 border border-warning/30 text-warning text-xs">
          <AlertCircle className="w-4 h-4 shrink-0 mt-0.5"/>
          <span>{meta.reason || "Dữ liệu khí hậu đang trong chế độ giảm tốc — kết quả chỉ mang tính tham khảo."}</span>
        </div>)}

      {missingElevation && (<div className="flex items-start gap-2 p-3 rounded-lg bg-warning/10 border border-warning/30 text-warning text-xs">
          <AlertCircle className="w-4 h-4 shrink-0 mt-0.5"/>
          <span>Chưa lấy được độ cao địa hình (Open-Meteo). Điểm rủi ro chỉ tính ngập lụt.</span>
        </div>)}

      <div className="rounded-lg border border-border bg-muted/20 p-2.5">
        <p className="mb-1.5 text-[10px] font-semibold uppercase tracking-wide text-muted-foreground/80">
          Thang màu rủi ro
        </p>
        <div className="flex flex-wrap gap-x-3 gap-y-1 text-[10px] text-muted-foreground">
          {[
            { label: "Rất thấp <15%", color: "#22c57e" },
            { label: "Thấp 15–30%", color: "#38bdf8" },
            { label: "Trung bình 30–50%", color: "#fb923c" },
            { label: "Cao 50–75%", color: "#f59e0b" },
            { label: "Rất cao ≥75%", color: "#ef4444" },
          ].map((item) => (<span key={item.label} className="inline-flex items-center gap-1">
              <span className="h-2 w-2 rounded-sm" style={{ backgroundColor: item.color }}/>
              {item.label}
            </span>))}
        </div>
      </div>

      {riskRanking.length === 0 && riskResult && (<div className="flex items-start gap-2 p-3 rounded-lg bg-muted/20 border border-border text-xs text-muted-foreground">
          <Info className="w-4 h-4 shrink-0 mt-0.5"/>
          <span>
            Không có ô nào vượt ngưỡng rủi ro đang hiển thị trong vùng này —
            đây là kết quả tốt, không phải lỗi tải dữ liệu.
          </span>
        </div>)}

      <div className="space-y-1">
        <div className="flex items-center gap-2 text-xs font-semibold text-foreground">
          <CloudRain className="w-3.5 h-3.5"/>
          <span>Bảng xếp hạng khu vực nguy cơ</span>
        </div>
        {typeof meta.grid_cells === "number" && (<p className="text-[10px] text-muted-foreground/70">
            {`Chỉ vẽ ${meta.grid_cells} ô có rủi ro ≥ ${Math.round((meta.min_display_risk ?? 0.2) * 100)}% trên đất liền`}
            {meta.cells_skipped_low_risk ? ` · ẩn ${meta.cells_skipped_low_risk} ô an toàn` : ""}
            {meta.cells_skipped_off_land ? ` · bỏ ${meta.cells_skipped_off_land} ô ngoài ranh giới tỉnh` : ""}
          </p>)}
        {!meta.has_weather && (<p className="text-[10px] text-muted-foreground/70">
            Chưa có dữ liệu thời tiết trực tiếp nên điểm rủi ro chỉ tính ngập lụt và địa hình trũng.
          </p>)}
        {riskRanking.length === 0 ? (<p className="text-[10px] text-muted-foreground/65">Chưa có dữ liệu.</p>) : (<div className="space-y-1">
            {visibleRisk.map((r: any, i: number) => (<div key={`${r.lat}:${r.lng}:${i}`} className="flex items-center gap-2 text-xs">
                <span className="w-4 text-muted-foreground/60 text-right">{i + 1}.</span>
                <span className="w-2 h-2 rounded-full" style={{ backgroundColor: riskLabelColor(r.risk_score) }}/>
                <div className="flex-1 min-w-0">
                  <span className="block truncate font-medium text-foreground">
                    {r.area || r.nearest_facility || "Vùng nguy cơ"}
                  </span>
                  <span className="block text-[10px] text-muted-foreground/70">
                    Ngập {Math.round((r.flood_risk || 0) * 100)}%
                    {r.nearest_facility_km != null ? ` · cách ${Number(r.nearest_facility_km).toFixed(1)} km` : ""}
                  </span>
                </div>
                <span className="font-bold" style={{ color: riskLabelColor(r.risk_score) }}>
                  {formatPct(r.risk_score * 100)}
                </span>
              </div>))}
            {riskRanking.length > visibleRiskCount ? (<button type="button" onClick={() => setVisibleRiskCount((c) => c + 50)} className="w-full rounded-lg border border-border/70 bg-muted/30 py-2 text-xs font-medium text-foreground/70 transition-colors hover:bg-muted/60 hover:text-foreground">{`Hiện thêm ${Math.min(50, riskRanking.length - visibleRiskCount)} ô nguy cơ (còn ${riskRanking.length - visibleRiskCount})`}</button>) : riskRanking.length > 30 ? (<p className="py-1 text-center text-[10px] text-muted-foreground/60">{`Đã hiện tất cả ${riskRanking.length} ô nguy cơ`}</p>) : null}
          </div>)}
      </div>

      <div className="border-t border-border pt-4 space-y-3">
        <div className="flex items-center gap-2 text-sm font-semibold text-foreground">
          <MapPin className="w-4 h-4 text-success"/>
          <span>Địa chỉ học an toàn</span>
        </div>

        <div className="grid grid-cols-2 gap-2 text-xs">
          <input type="number" step="0.001" value={altCenter.lat} onChange={(e) => setAltCenter({ ...altCenter, lat: clampBboxValue(e.target.value, -90, 90, altCenter.lat) })} className="form-input text-base sm:text-xs" placeholder="lat"/>
          <input type="number" step="0.001" value={altCenter.lng} onChange={(e) => setAltCenter({ ...altCenter, lng: clampBboxValue(e.target.value, -180, 180, altCenter.lng) })} className="form-input text-base sm:text-xs" placeholder="lng"/>
          <input type="number" step="1" value={altRadius} onChange={(e) => setAltRadius(Math.min(50, Math.max(1, parseInt(e.target.value) || 10)))} className="form-input text-base sm:text-xs" placeholder="km"/>
          <select value={altCategory} onChange={(e) => setAltCategory(e.target.value)} className="form-select text-base sm:text-sm">
            {CATEGORY_OPTIONS.map((opt) => (<option key={opt.value} value={opt.value}>{opt.label}</option>))}
          </select>
        </div>

        <button onClick={fetchAlternatives} disabled={altLoading} className="w-full flex items-center justify-center gap-2 py-2.5 rounded-lg bg-accent text-accent-foreground font-medium hover:bg-accent/80 disabled:opacity-60">
          {altLoading ? (<>
              <RefreshCw className="w-4 h-4 animate-spin"/> Đang tìm…
            </>) : (<>
              <MapPin className="w-4 h-4"/> Tìm nơi học an toàn
            </>)}
        </button>

        {safeAlts.length > 0 ? (<div className="space-y-1">
            {visibleAlts.map((f: any) => {
                const props = f.properties || {};
                return (<div key={props.id || `${props.lat}:${props.lng}`} className="p-2 rounded border border-success/20 bg-success/5">
                  <div className="font-medium text-foreground text-xs">{props.name}</div>
                  <div className="text-[10px] text-muted-foreground/70">
                    {props.category} · An toàn: {formatPct(props.safety_score * 100)} ·
                    Cách: {props.distance_km} km ({props.walk_time_min} phút)
                    {props.elevation_m && ` · ${props.elevation_m} m`}
                  </div>
                </div>);
            })}
            {safeAlts.length > visibleAltCount ? (<button type="button" onClick={() => setVisibleAltCount((c) => c + 50)} className="w-full rounded-lg border border-border/70 bg-muted/30 py-2 text-xs font-medium text-foreground/70 transition-colors hover:bg-muted/60 hover:text-foreground">{`Hiện thêm ${Math.min(50, safeAlts.length - visibleAltCount)} điểm thay thế (còn ${safeAlts.length - visibleAltCount})`}</button>) : safeAlts.length > 30 ? (<p className="py-1 text-center text-[10px] text-muted-foreground/60">{`Đã hiện tất cả ${safeAlts.length} điểm thay thế`}</p>) : null}
          </div>) : (<p className="text-[10px] text-muted-foreground/65">
            {altResult ? "Không tìm thấy nơi nào an toàn trong bán kính." : "Nhấn \"Tìm nơi học an toàn\" để bắt đầu."}
          </p>)}
      </div>

      {error && (<div className="p-3 rounded-lg bg-destructive/10 border border-destructive/30 text-destructive text-sm flex items-start gap-2">
          <AlertCircle className="w-4 h-4 shrink-0 mt-0.5"/>
          <span>{error}</span>
        </div>)}
    </div>);
}
function ClimateGuardianOverlayMap({ result, points }: {
    result: any;
    points: any[];
}) {
    const map = useMap();
    const data = useMemo(() => result || null, [result]);
    const alternatives = useMemo(() => result?.alternatives || null, [result]);
    const riskRanking = useMemo(() => data?.risk_ranking || [], [data]);
    const fitPoints = useMemo(() => {
        const pts: {
            lat: number;
            lng: number;
        }[] = [];
        (data?.features || []).forEach((f: any) => {
            const coords = f.geometry?.coordinates;
            if (coords && typeof coords[0] === "number") {
                if (Array.isArray(coords[0]) && typeof coords[0][0] === "number") {
                    const ring = coords[0];
                    const lat = ring.reduce((s: number, c: number[]) => s + c[1], 0) / ring.length;
                    const lng = ring.reduce((s: number, c: number[]) => s + c[0], 0) / ring.length;
                    pts.push({ lat, lng });
                }
                else if (typeof coords[1] === "number") {
                    pts.push({ lat: coords[1], lng: coords[0] });
                }
            }
        });
        (alternatives?.features || []).forEach((f: any) => {
            const coords = f.geometry?.coordinates;
            if (coords && typeof coords[1] === "number") {
                pts.push({ lat: coords[1], lng: coords[0] });
            }
        });
        return pts;
    }, [data, alternatives]);
    const didFitRef = useRef(false);
    useEffect(() => {
        if (fitPoints.length > 0 && !didFitRef.current) {
            const group = L.featureGroup();
            fitPoints.forEach((ll) => group.addLayer(L.marker([ll.lat, ll.lng], {})));
            const bounds = group.getBounds();
            if (bounds.isValid())
                map.fitBounds(bounds, { padding: [40, 40], maxZoom: 12 });
            group.clearLayers();
            didFitRef.current = true;
        }
    }, [fitPoints, map]);
    if (!data && !alternatives)
        return null;
    return (<>
      {data?.features?.length > 0 ? (<GeoJSON key={`climate-geojson-${data.fetchedAt ?? data.features?.length}`} data={data} style={(feature: any) => {
                const score = Number(feature?.properties?.risk_score ?? 0);
                const color = riskLabelColor(score);
                return {
                    color,
                    weight: 0,
                    fillColor: color,
                    fillOpacity: 0.25 + Math.min(1, Math.max(0, score)) * 0.45,
                };
            }} onEachFeature={(feature: any, layer: L.Layer) => {
                const props = feature.properties || {};
                const score = props.risk_score_pct ?? (props.risk_score * 100).toFixed(1);
                const level = props.risk_level || "rất thấp";
                const color = riskLabelColor(props.risk_score || 0);
                const colorHex = color.replace("#", "");
                layer.bindPopup(`
              <div class="font-sans text-xs text-foreground">
                <strong class="block" style="color:${color}">Rủi ro ${score}% (${level})</strong>
                <span class="block opacity-80 mt-0.5">
                  Ngập: ${props.flood_risk ? (props.flood_risk * 100).toFixed(0) : 0}% ·
                  Thời tiết: ${props.weather_risk ? (props.weather_risk * 100).toFixed(0) : 0}% ·
                  Địa hình: ${props.terrain_risk ? (props.terrain_risk * 100).toFixed(0) : 0}%
                </span>
                ${props.access_risk ? `<span class="block opacity-60">Cách cơ sở giáo dục gần nhất: ${props.nearest_facility_km} km</span>` : ""}
                ${props.elevation_m !== null && props.elevation_m !== undefined ? `<span class="block opacity-60">Độ cao: ${props.elevation_m} m</span>` : ""}
                ${props.nearest_facility ? `<span class="block opacity-60">Gần nhất: ${props.nearest_facility}</span>` : ""}
              </div>
            `);
            }}/>) : null}

      
      {riskRanking.slice(0, 15).map((r: any, idx: number) => {
            const lat = Number(r.lat);
            const lng = Number(r.lng);
            if (!Number.isFinite(lat) || !Number.isFinite(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180)
                return null;
            const pct = Number.isFinite(Number(r.risk_score_pct))
                ? Math.round(Number(r.risk_score_pct))
                : Math.round(Number(r.risk_score || 0) * 100);
            const icon = createPinIcon("hazard", { type: "amount", value: `${pct}%` });
            return (<Marker key={`climate-pin-${lat}:${lng}:${idx}`} position={[lat, lng]} icon={icon}>
              <Tooltip direction="top" offset={[0, -30]} opacity={1} className="climate-tooltip">
                <div className="flex items-center gap-1.5 text-xs">
                  <CloudRain className="w-3 h-3 text-destructive"/>
                  <span>{r.nearest_facility || r.area || "Vùng rủi ro"}</span>
                  <span className="font-bold text-destructive">• {pct}%</span>
                </div>
              </Tooltip>
              <Popup>
                <div className="max-w-xs space-y-1 font-sans text-xs">
                  <div className="flex items-center justify-between gap-2">
                    <strong className="text-sm text-foreground">
                      {r.nearest_facility || r.area || "Vùng rủi ro"}
                    </strong>
                    <span className="rounded-full px-1.5 py-0.5 text-[10px] font-bold" style={{ backgroundColor: riskLabelColor(r.risk_score || 0) + "22", color: riskLabelColor(r.risk_score || 0) }}>
                      {formatPct(pct)} · {r.risk_level || "rất thấp"}
                    </span>
                  </div>
                  <div className="grid grid-cols-2 sm:grid-cols-3 gap-1 text-[10px] text-muted-foreground/80">
                    <span>Ngập: {formatPct((r.flood_risk || 0) * 100)}</span>
                    <span>Thời tiết: {formatPct((r.weather_risk || 0) * 100)}</span>
                    <span>Địa hình: {formatPct((r.terrain_risk || 0) * 100)}</span>
                  </div>
                  {r.nearest_facility_km != null ? (<span className="block text-[10px] text-muted-foreground/70">
                      Cách cơ sở giáo dục gần nhất: {Number(r.nearest_facility_km).toFixed(1)} km
                    </span>) : null}
                  {r.elevation_m !== null && r.elevation_m !== undefined && (<span className="block text-[10px] text-muted-foreground/70">
                      Độ cao: {r.elevation_m} m
                    </span>)}
                  {r.reason && (<p className="border-t border-border/70 pt-1 text-[11px] leading-snug text-muted-foreground/80">
                      {r.reason}
                    </p>)}
                </div>
              </Popup>
            </Marker>);
        })}

      {alternatives?.features?.length > 0 ? ((alternatives.features as any[]).map((f: any, idx: number) => {
            const coords = f.geometry?.coordinates;
            if (!coords || typeof coords[1] !== "number")
                return null;
            const props = f.properties || {};
            return (<Marker key={`alt-${idx}`} position={[coords[1], coords[0]]} icon={L.divIcon({
                    className: "edumap-climate-marker shadow",
                    html: `<div class="relative flex items-center justify-center bg-success/20 rounded-full" style="width:26px;height:26px"><svg viewBox="0 0 24 24" class="w-5 h-5 text-success fill-current"><path d="M20 6L9 17l-4-4"/></svg></div>`,
                    iconSize: [26, 26],
                    iconAnchor: [13, 27],
                    popupAnchor: [0, -32],
                })}>
              <Popup>
                <div className="font-sans text-xs text-foreground">
                  <strong className="block text-success">{props.name}</strong>
                  <span className="block opacity-80 mt-0.5">
                    An toàn: {(props.safety_score * 100).toFixed(0)}% ·
                    Cách: {props.distance_km} km ({props.walk_time_min} phút đi bộ)
                  </span>
                  {props.elevation_m && (<span className="block opacity-60">Độ cao: {props.elevation_m} m</span>)}
                </div>
              </Popup>
            </Marker>);
        })) : null}
    </>);
}
export function ClimateGuardianOverlay({ result, points, onFeatureSelect }: ToolOverlayProps) {
    return <ClimateGuardianOverlayMap result={result} points={points}/>;
}
const ClimateGuardianTool = {
    id: "climate",
    label: "Bảo vệ khí hậu",
    longLabel: "AI Bảo Vệ Khí Hậu",
    icon: CloudRain,
    description: "Bản đồ rủi ro ngập lụt + nơi học an toàn.",
    longDescription: "Tô màu lưới ô ~1 km² theo rủi ro ngập lụt và địa hình trũng trên địa bàn tỉnh, kèm đề xuất nơi học tập an toàn hơn.",
    authRequired: true,
    hideBaseLayers: false,
    defaultCenter: { lat: 10.9525, lng: 106.8778 },
    Panel: ClimateGuardianPanel,
    Overlay: ClimateGuardianOverlay,
};
export default ClimateGuardianTool;
