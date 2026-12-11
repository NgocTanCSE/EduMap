"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import React, { useState, useEffect, useCallback } from "react";
import { Leaf, Clock, Users, RefreshCw, AlertCircle, BarChart3 } from "lucide-react";
import { toast } from "@/src/lib/toast";
import { fetchWithRetry } from "@/src/lib/fetch-with-retry";
import { Marker, Popup, Tooltip, Circle } from "react-leaflet";
import type { ToolPanelProps, ToolOverlayProps } from "./types";
import { createPinIcon, type PinBadge } from "../PinTheme";
interface GreenChallenge {
    id: string;
    title: string;
    description: string;
    status: "active";
    carbon_saved_kg: number;
    participants_count: number;
    points?: number;
    lat: number;
    lng: number;
    address?: string;
    created_by?: string;
}
const STATUS_HALO_COLOR: Record<string, {
    color: string;
    label: string;
}> = {
    active: { color: "#10b981", label: "Đang diễn ra" },
};
const STATUS_FILTER_LABELS: Record<string, string> = {
    all: "Tất cả",
    active: "Đang diễn ra",
};
function greenBadge(challenge: GreenChallenge): PinBadge | undefined {
    if (challenge.status !== "active")
        return undefined;
    return { type: "progress", value: Math.min(100, Math.round((challenge.participants_count / 50) * 100)) };
}
export function GreenPanel({ viewport, result, onResult, loading, setLoading, error, setError, active, user, }: ToolPanelProps) {
    const [challenges, setChallenges] = useState<GreenChallenge[]>([]);
    const [filter, setFilter] = useState("all");
    const [visibleCount, setVisibleCount] = useState(30);
    useEffect(() => {
        if (!active)
            return;
        fetchChallenges();
    }, [active]);
    useEffect(() => {
        setVisibleCount(30);
    }, [filter]);
    const fetchChallenges = useCallback(async () => {
        try {
            setLoading(true);
            setError(null);
            const response = await fetchWithRetry("/api/green/challenges");
            if (!response.ok)
                throw new Error("Không thể tải thử thách xanh");
            const data = await response.json();
            const items: GreenChallenge[] = Array.isArray(data?.data) ? data.data : Array.isArray(data) ? data : [];
            setChallenges(items);
            onResult(items);
        }
        catch (err: any) {
            setError(err.message || "Lỗi khi tải thử thách xanh");
            toast.error("Không thể tải thử thách xanh");
        }
        finally {
            setLoading(false);
        }
    }, [setLoading, setError, onResult]);
    const filtered = challenges.filter((c) => {
        if (filter === "all")
            return true;
        return c.status === filter;
    });
    const totalPoints = challenges.reduce((sum, c) => sum + (c.points || 0), 0);
    const totalCarbon = challenges.reduce((sum, c) => sum + (c.carbon_saved_kg || 0), 0);
    const totalParticipants = challenges.reduce((sum, c) => sum + (c.participants_count || 0), 0);
    const visibleItems = filtered.slice(0, visibleCount);
    if (!active)
        return null;
    return (<div className="space-y-3">
      <div className="flex items-center justify-between">
        <h3 className="text-sm font-medium text-foreground flex items-center gap-2">
          <Leaf className="w-4 h-4 text-success"/> Thử thách xanh
        </h3>
        <button onClick={fetchChallenges} disabled={loading} className="p-1 rounded-lg hover:bg-muted/50 text-muted-foreground" title="Làm mới">
          {loading ? <RefreshCw className="w-3 h-3 animate-spin"/> : <RefreshCw className="w-3 h-3"/>}
        </button>
      </div>

      <div className="grid grid-cols-2 sm:grid-cols-3 gap-2 text-center text-xs">
        <div className="p-2 rounded-lg bg-muted/20">
          <div className="font-bold text-success">{totalCarbon} kg</div>
          <div className="text-muted-foreground/60">CO₂ tiết kiệm</div>
        </div>
        <div className="p-2 rounded-lg bg-muted/20">
          <div className="font-bold text-success">{totalParticipants}</div>
          <div className="text-muted-foreground/60">Người tham gia</div>
        </div>
        <div className="p-2 rounded-lg bg-muted/20">
          <div className="font-bold text-success">{totalPoints}</div>
          <div className="text-muted-foreground/60">Điểm xanh</div>
        </div>
      </div>

      <div className="flex gap-1.5 text-[10px] flex-wrap">
        {Object.entries(STATUS_FILTER_LABELS).map(([key, label]) => {
            const on = filter === key;
            const halo = STATUS_HALO_COLOR[key] || STATUS_HALO_COLOR.active;
            return (<button key={key} onClick={() => setFilter(key)} aria-pressed={on} className={`px-2 py-1 rounded transition-all border ${on
                    ? "bg-primary text-primary-foreground border-primary"
                    : "border-border/70 bg-background/40 text-muted-foreground hover:text-foreground"}`}>
              {key !== "all" && (<span className="w-1.5 h-1.5 rounded-full inline-block mr-1" style={{ backgroundColor: halo.color }}/>)}
              {label}
            </button>);
        })}
      </div>

      
      {filtered.length > 0 ? (<div className="space-y-1">
          {visibleItems.map((c) => (<div key={c.id} className="text-xs p-2 rounded-lg border border-border hover:bg-muted/30">
              <div className="flex items-center gap-1.5 font-medium text-foreground">
                {c.status === "active" ? (<Clock className="w-3 h-3 text-warning"/>) : (<BarChart3 className="w-3 h-3 text-info"/>)}
                {c.title}
              </div>
              {c.carbon_saved_kg > 0 && (<p className="text-muted-foreground/60 mt-0.5">
                  • CO₂ tiết kiệm: {c.carbon_saved_kg} kg
                </p>)}
              {c.participants_count > 0 && (<div className="flex items-center gap-1 text-muted-foreground/60 mt-0.5">
                  <Users className="w-3 h-3"/> {c.participants_count} người
                </div>)}
              {(c.points ?? 0) > 0 && (<p className="text-muted-foreground/60 mt-0.5">
                  • {c.points} điểm
                </p>)}
            </div>))}
          {filtered.length > visibleCount ? (<button type="button" onClick={() => setVisibleCount((c) => c + 50)} className="w-full rounded-lg border border-border/70 bg-muted/30 py-2 text-xs font-medium text-foreground/70 transition-colors hover:bg-muted/60 hover:text-foreground">{`Hiện thêm ${Math.min(50, filtered.length - visibleCount)} hoạt động (còn ${filtered.length - visibleCount})`}</button>) : filtered.length > 30 ? (<p className="py-1 text-center text-[10px] text-muted-foreground/60">{`Đã hiện tất cả ${filtered.length} mục`}</p>) : null}
        </div>) : (!loading && <p className="text-xs text-muted-foreground/60">Chưa có thử thách nào.</p>)}

      {error && (<div className="flex items-center gap-1.5 p-2 text-xs text-muted-foreground/60 bg-muted/10 rounded-lg">
          <AlertCircle className="w-3 h-3"/>
          {error}
        </div>)}
    </div>);
}
export function GreenOverlay({ result, loading, points, viewport }: ToolOverlayProps) {
    const challenges: GreenChallenge[] = result || [];
    if (!challenges.length)
        return null;
    return (<>
      {challenges.map((c) => {
            const lat = Number(c.lat);
            const lng = Number(c.lng);
            if (!Number.isFinite(lat) || !Number.isFinite(lng) ||
                Math.abs(lat) > 90 || Math.abs(lng) > 180)
                return null;
            const halo = STATUS_HALO_COLOR[c.status] || STATUS_HALO_COLOR.active;
            const icon = createPinIcon("green", greenBadge(c));
            return (<React.Fragment key={c.id}>
            
            <Circle center={[lat, lng]} radius={220} pathOptions={{
                    color: halo.color,
                    fillColor: halo.color,
                    fillOpacity: 0.08,
                    weight: 2,
                    dashArray: "4 4",
                }}/>
            
            <Marker position={[lat, lng]} icon={icon} eventHandlers={{
                    click: () => {
                    },
                }}>
              <Tooltip direction="top" offset={[0, -30]} opacity={1} className="green-status-tooltip">
                <div className="flex items-center gap-1.5 text-xs">
                  <span className="w-2 h-2 rounded-full" style={{ backgroundColor: halo.color }}/>
                  <span className="font-bold">{c.title}</span>
                  <span className="text-muted-foreground/70">[{halo.label}]</span>
                </div>
              </Tooltip>
              <Popup>
                <div className="space-y-1 max-w-xs">
                  <div className="font-medium text-sm">{c.title}</div>
                  <div className="text-xs text-muted-foreground/70">
                    {halo.label} · CO₂: {c.carbon_saved_kg} kg
                  </div>
                  {c.participants_count > 0 && (<div className="text-xs text-muted-foreground/70">
                      {c.participants_count} người tham gia
                    </div>)}
                  {(c.points ?? 0) > 0 && (<div className="text-xs text-muted-foreground/70">
                      • {c.points} điểm
                    </div>)}
                </div>
              </Popup>
            </Marker>
          </React.Fragment>);
        })}
    </>);
}
const GreenTool = {
    id: "green",
    label: "Xanh",
    longLabel: "Thử thách xanh",
    icon: Leaf,
    description: "Hiển thị thử thách sống xanh trên bản đồ.",
    longDescription: "Hiển thị các thử thách xanh và hoạt động sinh thái trên bản đồ.",
    authRequired: false,
    hideBaseLayers: false,
    Panel: GreenPanel,
    Overlay: GreenOverlay,
};
export default GreenTool;
