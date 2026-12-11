"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import React, { useState, useEffect, useCallback } from "react";
import { Wifi, MapPin, Navigation, Eye, EyeOff, RefreshCw, AlertCircle, CheckCircle2 } from "lucide-react";
import { toast } from "@/src/lib/toast";
import { fetchWithRetry } from "@/src/lib/fetch-with-retry";
import { unwrapApiResponse } from "@/src/lib/api-utils";
import { Marker, Popup, Circle, Tooltip } from "react-leaflet";
import type { ToolPanelProps, ToolOverlayProps } from "./types";
import { createPinIcon, type PinBadge } from "../PinTheme";
interface WifiLocation {
    id: string;
    name: string;
    ssid?: string;
    description?: string;
    address?: string;
    is_free?: boolean | null;
    is_verified?: boolean;
    speed_mbps?: number | null;
    speedLabel?: string;
    lat?: number;
    lng?: number;
    location?: {
        type: string;
        coordinates: [
            number,
            number
        ];
    } | [
        number,
        number
    ];
    coordinates?: {
        type: string;
        coordinates: [
            number,
            number
        ];
    } | [
        number,
        number
    ];
}
function deriveWifiMeta(loc: WifiLocation): {
    isFree: boolean | null;
    speedLabel: string;
} {
    const text = `${loc?.name || ""} ${loc?.description || ""}`.toLowerCase();
    let isFree = loc?.is_free ?? null;
    if (isFree === null && /miễn phí|free wifi|wifi công cộng/i.test(text)) {
        isFree = true;
    }
    const mbps = typeof loc?.speed_mbps === "number" ? loc.speed_mbps : null;
    let speedLabel = "Chưa đo";
    if (mbps !== null && mbps > 0) {
        speedLabel = mbps >= 100 ? "Rất nhanh" : mbps >= 30 ? "Nhanh" : "Ổn định";
    }
    else if (/cáp quang|fiber|siêu tốc/i.test(text)) {
        speedLabel = "Rất nhanh";
    }
    else if (/tốc độ cao|high-speed/i.test(text)) {
        speedLabel = "Nhanh";
    }
    return { isFree, speedLabel };
}
function withWifiMeta(locs: WifiLocation[]): WifiLocation[] {
    return (Array.isArray(locs) ? locs : []).map((w) => {
        const meta = deriveWifiMeta(w);
        return { ...w, is_free: meta.isFree, speedLabel: meta.speedLabel };
    });
}
function wifiBadge(loc: WifiLocation): PinBadge | undefined {
    if (loc.is_verified)
        return { type: "verified" };
    if (loc.is_free === true)
        return { type: "new" };
    return undefined;
}
const SPEED_COLOR: Record<string, string> = {
    "Rất nhanh": "#22c55e",
    "Nhanh": "#3b82f6",
    "Ổn định": "#f59e0b",
    "Chưa đo": "#94a3b8",
};
const SPEED_RADIUS: Record<string, number> = {
    "Rất nhanh": 400,
    "Nhanh": 300,
    "Ổn định": 200,
};
const getSpeedColor = (label?: string): string => SPEED_COLOR[label || ""] || "#94a3b8";
const getSpeedRadius = (label?: string): number => SPEED_RADIUS[label || ""] || 150;
const getFreeColor = (isFree: boolean): string => isFree ? "#10b981" : "#f59e0b";
function WifiPanel({ viewport, result, onResult, loading, setLoading, error, setError, active, user, }: ToolPanelProps) {
    const [wifiLocations, setWifiLocations] = useState<WifiLocation[]>([]);
    const [showLayer, setShowLayer] = useState(true);
    const [nearby, setNearby] = useState(false);
    const [visibleCount, setVisibleCount] = useState(30);
    useEffect(() => { setVisibleCount(30); }, [wifiLocations]);
    useEffect(() => {
        if (!active)
            return;
        fetchWifiLocations();
    }, [active]);
    const fetchWifiLocations = useCallback(async () => {
        try {
            setLoading(true);
            setError(null);
            const response = await fetchWithRetry("/api/wifi/locations");
            if (!response.ok)
                throw new Error("Không thể tải danh sách Wifi");
            const data = await response.json();
            const locations = unwrapApiResponse<any>(data);
            const raw = Array.isArray(data?.data) ? data.data : Array.isArray(locations) ? locations : [];
            const locs = withWifiMeta(raw);
            setWifiLocations(locs);
            onResult(locs);
        }
        catch (err: any) {
            setError(err.message || "Lỗi khi tải Wifi");
            toast.error("Không thể tải danh sách Wifi");
        }
        finally {
            setLoading(false);
        }
    }, [setLoading, setError, onResult]);
    const getNearbyWifi = async () => {
        if (!navigator.geolocation) {
            toast.error("Trình duyệt không hỗ trợ định vị.");
            return;
        }
        navigator.geolocation.getCurrentPosition(async (pos) => {
            const { latitude, longitude } = pos.coords;
            try {
                setNearby(true);
                const response = await fetchWithRetry(`/api/wifi/locations/nearby?lat=${latitude}&lng=${longitude}`);
                if (!response.ok)
                    throw new Error(`HTTP ${response.status}`);
                const data = await response.json();
                const locations = unwrapApiResponse<any>(data);
                const raw = Array.isArray(data?.data) ? data.data : Array.isArray(locations) ? locations : [];
                const locs = withWifiMeta(raw);
                setWifiLocations(locs);
                onResult(locs);
            }
            catch (err: any) {
                toast.error("Không thể tìm Wifi gần đây.");
            }
            finally {
                setNearby(false);
            }
        }, () => {
            toast.error("Không thể lấy vị trí. Kiểm tra quyền định vị của trình duyệt.");
        }, { timeout: 10000 });
    };
    const freeCount = wifiLocations.filter((w) => w.is_free === true).length;
    const paidCount = wifiLocations.filter((w) => w.is_free === false).length;
    const verifiedCount = wifiLocations.filter((w) => w.is_verified).length;
    const fastCount = wifiLocations.filter((w) => w.speedLabel === "Rất nhanh").length;
    const visibleWifi = wifiLocations.slice(0, visibleCount);
    if (!active)
        return null;
    return (<div className="space-y-3">
      <div className="flex items-center justify-between">
        <h3 className="text-sm font-medium text-foreground flex items-center gap-2">
          <Wifi className="w-4 h-4 text-primary"/> Trạm Wifi
        </h3>
        <button onClick={() => setShowLayer(!showLayer)} className="p-1 rounded-lg hover:bg-muted/50 text-muted-foreground/60" title={showLayer ? "Ẩn lớp Wifi" : "Hiện lớp Wifi"}>
          {showLayer ? <EyeOff className="w-3 h-3"/> : <Eye className="w-3 h-3"/>}
        </button>
      </div>

      
      <div className="flex gap-2">
        <button onClick={fetchWifiLocations} disabled={loading} className="flex-1 flex items-center justify-center gap-1.5 py-1.5 text-xs rounded-lg bg-primary text-primary-foreground hover:bg-primary/90 disabled:opacity-60">
          {loading ? <RefreshCw className="w-3 h-3 animate-spin"/> : <Wifi className="w-3 h-3"/>}
          Tải lại
        </button>
        <button onClick={getNearbyWifi} disabled={nearby} className="flex-1 flex items-center justify-center gap-1.5 py-1.5 text-xs rounded-lg border border-border hover:bg-muted/30">
          {nearby ? <RefreshCw className="w-3 h-3 animate-spin"/> : <Navigation className="w-3 h-3"/>}
          Gần đây
        </button>
      </div>

      
      <div className="flex flex-wrap gap-1.5 text-[10px]">
        <span className="px-1.5 py-0.5 rounded bg-success/30 text-success">
          Miễn phí: {freeCount}
        </span>
        <span className="px-1.5 py-0.5 rounded bg-warning/15 text-warning">
          Trả tiền: {paidCount}
        </span>
        <span className="px-1.5 py-0.5 rounded bg-info/15 text-info">
          Tốc độ cao: {fastCount}
        </span>
        {verifiedCount > 0 && (<span className="px-1.5 py-0.5 rounded bg-accent/20 text-accent">
            <CheckCircle2 className="w-3 h-3 inline mr-0.5"/> Đã xác minh: {verifiedCount}
          </span>)}
      </div>

      
      <div className="flex gap-2 text-[10px] text-muted-foreground/60">
        <span>• Rất nhanh: <MapPin className="w-2 h-2 inline text-success"/> 400m</span>
        <span>• Nhanh: <MapPin className="w-2 h-2 inline text-info"/> 300m</span>
        <span>• Ổn định: <MapPin className="w-2 h-2 inline text-warning"/> 200m</span>
      </div>

      
      {wifiLocations.length > 0 ? (<div className="space-y-1">
          {visibleWifi.map((w) => (<div key={w.id} className="text-xs p-2 rounded-lg border border-border hover:bg-muted/30">
              <div className="flex items-center gap-1.5 font-medium text-foreground">
                {w.is_verified && <CheckCircle2 className="w-3 h-3 text-success"/>}
                {w.name || w.ssid}
              </div>
              <div className="flex items-center gap-1.5 mt-0.5">
                <span className={`text-xs px-1.5 py-0.5 rounded ${w.is_free === true
                ? "bg-success/30 text-success"
                : w.is_free === false
                    ? "bg-orange-100/30 text-orange-600"
                    : "bg-muted/40 text-muted-foreground"}`}>
                  {w.is_free === true ? "Miễn phí" : w.is_free === false ? "Trả tiền" : "Chưa rõ"}
                </span>
                <span className="text-muted-foreground/60">• {w.speedLabel}</span>
              </div>
              {w.address && <p className="text-muted-foreground/60 mt-0.5">{w.address}</p>}
            </div>))}
          {wifiLocations.length > visibleCount ? (<button type="button" onClick={() => setVisibleCount((c) => c + 50)} className="w-full rounded-lg border border-border/70 bg-muted/30 py-2 text-xs font-medium text-foreground/70 transition-colors hover:bg-muted/60 hover:text-foreground">
              {`Hiện thêm ${Math.min(50, wifiLocations.length - visibleCount)} điểm (còn ${wifiLocations.length - visibleCount})`}
            </button>) : (wifiLocations.length > 30 ? (<p className="py-1 text-center text-[10px] text-muted-foreground/60">{`Đã hiện tất cả ${wifiLocations.length} điểm`}</p>) : null)}
        </div>) : (!loading && <p className="text-xs text-muted-foreground/60">Chưa có dữ liệu Wifi.</p>)}

      {error && (<div className="flex items-center gap-1.5 p-2 text-xs text-muted-foreground/60 bg-muted/10 rounded-lg">
          <AlertCircle className="w-3 h-3"/>
          {error}
        </div>)}
    </div>);
}
function WifiOverlay({ result }: ToolOverlayProps) {
    const locations: WifiLocation[] = result || [];
    if (!locations.length)
        return null;
    const getCoords = (loc: WifiLocation): [
        number,
        number
    ] | null => {
        const isValid = (lat: number, lng: number) => Number.isFinite(lat) && Number.isFinite(lng) &&
            Math.abs(lat) <= 90 && Math.abs(lng) <= 180;
        const flatLat = Number(loc.lat);
        const flatLng = Number(loc.lng);
        if (isValid(flatLat, flatLng))
            return [flatLat, flatLng];
        let geo: any = (loc as any).coordinates ?? (loc as any).location ?? null;
        if (typeof geo === "string") {
            try {
                geo = JSON.parse(geo);
            }
            catch {
                geo = null;
            }
        }
        if (Array.isArray(geo) && geo.length >= 2) {
            const lng = Number(geo[0]);
            const lat = Number(geo[1]);
            return isValid(lat, lng) ? [lat, lng] : null;
        }
        if (geo && Array.isArray(geo.coordinates) && geo.coordinates.length >= 2) {
            const lng = Number(geo.coordinates[0]);
            const lat = Number(geo.coordinates[1]);
            return isValid(lat, lng) ? [lat, lng] : null;
        }
        return null;
    };
    return (<>
      {locations.map((loc) => {
            const coords = getCoords(loc);
            if (!coords)
                return null;
            const [lat, lng] = coords;
            const speedColor = getSpeedColor(loc.speedLabel);
            const radius = getSpeedRadius(loc.speedLabel);
            const icon = createPinIcon("wifi", wifiBadge(loc));
            return (<React.Fragment key={loc.id || `${lat}-${lng}`}>
            
            <Circle center={[lat, lng]} radius={radius} pathOptions={{
                    color: speedColor,
                    fillColor: speedColor,
                    fillOpacity: 0.07,
                    weight: 1.5,
                    dashArray: "5 3",
                }}/>
            
            <Marker position={[lat, lng]} icon={icon}>
              <Tooltip direction="top" offset={[0, -30]} opacity={1} className="wifi-tooltip">
                <div className="flex items-center gap-1.5 text-xs">
                  <Wifi className="w-3 h-3 text-warning"/>
                  <span className="font-bold">{loc.name || loc.ssid}</span>
                  <span className="text-muted-foreground/70">• {loc.is_free === true ? "Miễn phí" : loc.is_free === false ? "Trả tiền" : "Chưa rõ"}</span>
                </div>
              </Tooltip>
              <Popup>
                <div className="space-y-1 max-w-xs">
                  <div className="font-medium text-sm">{loc.name || loc.ssid}</div>
                  <div className="flex items-center gap-1.5 mt-1">
                    <span className={`text-xs px-1.5 py-0.5 rounded ${loc.is_free === true
                    ? "bg-success/30 text-success"
                    : loc.is_free === false
                        ? "bg-orange-100/30 text-orange-600"
                        : "bg-muted/40 text-muted-foreground"}`}>
                      {loc.is_free === true ? "Miễn phí" : loc.is_free === false ? "Trả tiền" : "Chưa rõ"}
                    </span>
                    <span className="text-xs text-muted-foreground/70">• {loc.speedLabel}</span>
                  </div>
                  {loc.address && <p className="text-xs text-muted-foreground/70">{loc.address}</p>}
                  {loc.is_verified && (<div className="flex items-center gap-1 text-xs text-success">
                      <CheckCircle2 className="w-3 h-3"/> Đã xác minh
                    </div>)}
                </div>
              </Popup>
            </Marker>
          </React.Fragment>);
        })}
    </>);
}
const WifiTool = {
    id: "wifi",
    label: "Wifi",
    longLabel: "Trạm Wifi",
    icon: Wifi,
    description: "Hiển thị trạm Wifi miễn phí và trả tiền trên bản đồ.",
    longDescription: "Hiển thị trạm Wifi trên bản đồ với phân màu theo tốc độ và loại (miễn phí/trả tiền).",
    authRequired: false,
    hideBaseLayers: false,
    Panel: WifiPanel,
    Overlay: WifiOverlay,
};
export { WifiPanel, WifiOverlay };
export default WifiTool;
