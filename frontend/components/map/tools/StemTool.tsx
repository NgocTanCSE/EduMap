"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import React, { useState, useEffect, useCallback, useMemo } from "react";
import { Atom, MapPin, MonitorSmartphone, Calendar, Loader2, RefreshCw, AlertCircle, Search, ShieldCheck, CheckCircle2, X, Clock } from "lucide-react";
import { toast } from "@/src/lib/toast";
import { Marker, Popup, Tooltip, Circle, useMap } from "react-leaflet";
import type { ToolPanelProps, ToolOverlayProps } from "./types";
import { createPinIcon } from "../PinTheme";
import { BookmarkButton } from "@/components/ui/BookmarkButton";
import { stemService, StemLab, StemBooking } from "@/src/services/stem.service";
import { authService } from "@/src/services/auth.service";
import { useAuth } from "@/src/contexts/AuthContext";
let mapRef: any = null;
function MapBridge() {
    const map = useMap();
    useEffect(() => {
        mapRef = map;
        return () => {
            if (mapRef === map)
                mapRef = null;
        };
    }, [map]);
    return null;
}
function focusLab(lat: number, lng: number) {
    if (mapRef && Number.isFinite(lat) && Number.isFinite(lng)) {
        mapRef.flyTo([lat, lng], 16, { duration: 0.6 });
    }
}
function labAddress(lab: StemLab): string {
    const raw: any = lab;
    return raw?.address || raw?.locationPointText || "Chưa cập nhật địa chỉ";
}
function labCoords(lab: StemLab): [number, number] | null {
    const raw: any = lab;
    const wkt: string | undefined = raw?.locationPoint || (typeof raw?.location === "string" ? raw.location : undefined);
    if (wkt) {
        const matched = wkt.match(/POINT\(\s*(-?\d+(?:\.\d+)?)\s+(-?\d+(?:\.\d+)?)\s*\)/i);
        if (matched) {
            const lng = Number(matched[1]);
            const lat = Number(matched[2]);
            if (Number.isFinite(lat) && Number.isFinite(lng) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180) {
                return [lat, lng];
            }
        }
    }
    const loc: any = raw?.location;
    const valid = (lat: number, lng: number) => Number.isFinite(lat) && Number.isFinite(lng) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180;
    if (loc && typeof loc === "object") {
        if (Array.isArray(loc.coordinates) && loc.coordinates.length >= 2) {
            const lng = Number(loc.coordinates[0]);
            const lat = Number(loc.coordinates[1]);
            return valid(lat, lng) ? [lat, lng] : null;
        }
        const lat = Number(loc.lat ?? loc.latitude);
        const lng = Number(loc.lng ?? loc.longitude);
        if (valid(lat, lng))
            return [lat, lng];
    }
    if (typeof loc === "string") {
        try {
            return labCoords({ ...lab, location: JSON.parse(loc) });
        }
        catch {
            return null;
        }
    }
    return null;
}
function StemPanel({ result, onResult, loading, setLoading, error, setError, active }: ToolPanelProps) {
    const { isLoggedIn } = useAuth();
    const [labs, setLabs] = useState<StemLab[]>([]);
    const [bookings, setBookings] = useState<StemBooking[]>([]);
    const [bookingsLoading, setBookingsLoading] = useState(false);
    const [searchTerm, setSearchTerm] = useState("");
    const [bookingLab, setBookingLab] = useState<StemLab | null>(null);
    const [equipment, setEquipment] = useState("");
    const [date, setDate] = useState("");
    const [time, setTime] = useState("");
    const [duration, setDuration] = useState("2");
    const [booking, setBooking] = useState(false);
    const [showBookings, setShowBookings] = useState(true);
    const [visibleCount, setVisibleCount] = useState(30);
    const fetchLabs = useCallback(async () => {
        try {
            setLoading(true);
            setError(null);
            const data: any = await stemService.getLabs();
            const list: StemLab[] = Array.isArray(data)
                ? data
                : Array.isArray(data?.items)
                    ? data.items
                    : Array.isArray(data?.data)
                        ? data.data
                        : [];
            setLabs(list);
            onResult(list);
        }
        catch (err: any) {
            setError(err?.message || "Không thể tải danh sách STEM Lab");
            toast.error("Không thể tải danh sách STEM Lab");
        }
        finally {
            setLoading(false);
        }
    }, [setLoading, setError, onResult]);
    const fetchBookings = useCallback(async () => {
        if (!authService.isLoggedIn()) {
            setBookings([]);
            return;
        }
        try {
            setBookingsLoading(true);
            const list = await stemService.getMyBookings();
            setBookings(list);
        }
        catch {
            setBookings([]);
        }
        finally {
            setBookingsLoading(false);
        }
    }, []);
    useEffect(() => {
        if (!active || result !== null)
            return;
        void fetchLabs();
    }, [active]);
    useEffect(() => {
        if (!active)
            return;
        void fetchBookings();
    }, [active, fetchBookings]);
    const filtered = useMemo(() => labs.filter((lab) => (lab.name || "").toLowerCase().includes(searchTerm.toLowerCase()) ||
        (lab.address || "").toLowerCase().includes(searchTerm.toLowerCase())), [labs, searchTerm]);
    useEffect(() => {
        setVisibleCount(30);
    }, [searchTerm]);
    const openBooking = (lab: StemLab, eq: string) => {
        if (!authService.isLoggedIn()) {
            toast.error("Vui lòng đăng nhập để đặt thiết bị");
            return;
        }
        setBookingLab(lab);
        setEquipment(eq);
        setDate("");
        setTime("");
        setDuration("2");
    };
    const handleBook = async () => {
        if (!bookingLab || !equipment)
            return;
        if (!date || !time) {
            toast.error("Vui lòng chọn ngày và giờ");
            return;
        }
        const start = new Date(`${date}T${time}:00`);
        const end = new Date(start.getTime() + Number(duration) * 60 * 60 * 1000);
        if (start < new Date()) {
            toast.error("Thời gian đặt phải trong tương lai");
            return;
        }
        try {
            setBooking(true);
            const res = await stemService.bookEquipment(bookingLab.id, equipment, start.toISOString(), end.toISOString());
            toast.success(`Đặt thành công! Mã: ${res.receiptCode || res.booking_id || res.id}`);
            setBookingLab(null);
            await fetchBookings();
            setShowBookings(true);
        }
        catch (err: any) {
            toast.error(err?.message || "Đặt thiết bị thất bại");
        }
        finally {
            setBooking(false);
        }
    };
    const cancelBooking = async (id: string) => {
        try {
            await stemService.updateBookingStatus(id, "cancelled");
            toast.success("Đã huỷ lịch đặt.");
            await fetchBookings();
        }
        catch (err: any) {
            toast.error(err?.message || "Không huỷ được lịch đặt");
        }
    };
    if (!active)
        return null;
    const visibleLabs = filtered.slice(0, visibleCount);
    const activeBookings = bookings.filter((b) => b.status !== "cancelled" && b.status !== "completed");
    const pastBookings = bookings.filter((b) => b.status === "cancelled" || b.status === "completed");
    const STATUS_LABELS: Record<string, string> = {
        pending: "Chờ xác nhận",
        confirmed: "Đã xác nhận",
        completed: "Đã hoàn thành",
        cancelled: "Đã huỷ",
        no_show: "Vắng mặt",
    };
    const fmtTime = (iso?: string | null) => {
        if (!iso)
            return "—";
        const d = new Date(iso);
        return Number.isNaN(d.getTime()) ? String(iso) : d.toLocaleString("vi-VN", { day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit" });
    };
    return (<div className="space-y-3">
      <div className="flex items-center justify-between">
        <h3 className="flex items-center gap-2 text-sm font-medium text-foreground">
          <Atom className="w-4 h-4 text-destructive"/> Phòng Lab STEM
        </h3>
        <button onClick={fetchLabs} disabled={loading} className="rounded-lg p-1 text-muted-foreground hover:bg-muted/50" title="Làm mới">
          <RefreshCw className={`w-3 h-3 ${loading ? "animate-spin" : ""}`}/>
        </button>
      </div>

      <div className="relative">
        <Search className="absolute left-2.5 top-1/2 h-3 w-3 -translate-y-1/2 text-muted-foreground"/>
        <input type="text" placeholder="Tìm phòng lab, địa chỉ..." value={searchTerm} onChange={(e) => setSearchTerm(e.target.value)} className="h-9 w-full rounded-lg border border-border bg-background pl-8 pr-2 text-xs outline-none focus:border-primary"/>
      </div>

      {isLoggedIn && bookings.length > 0 && (<div className="rounded-lg border border-border">
          <button type="button" onClick={() => setShowBookings((v) => !v)} className="flex w-full items-center justify-between px-2.5 py-2 text-xs font-medium text-foreground hover:bg-muted/40">
            <span className="flex items-center gap-1.5">
              <Calendar className="h-3.5 w-3.5 text-primary"/> Lịch đã đặt
              <span className="rounded-full bg-primary/15 px-1.5 text-[10px] font-semibold text-primary">{bookings.length}</span>
            </span>
            {bookingsLoading ? <Loader2 className="h-3 w-3 animate-spin text-muted-foreground"/> : <span className="text-[10px] text-muted-foreground">{showBookings ? "Ẩn" : "Hiện"}</span>}
          </button>
          {showBookings && (<div className="space-y-1.5 border-t border-border p-2">
              {activeBookings.map((b) => (<div key={b.id} className="rounded-md border border-border bg-muted/20 p-2 text-xs">
                  <div className="flex items-start justify-between gap-2">
                    <div className="min-w-0">
                      <p className="truncate font-semibold text-foreground">{b.equipmentName}</p>
                      <p className="truncate text-[10px] text-muted-foreground">{b.labName || b.labId}</p>
                    </div>
                    <span className={`shrink-0 rounded px-1.5 py-0.5 text-[10px] font-bold uppercase ${b.status === "confirmed" ? "bg-success/15 text-success" : "bg-warning/15 text-warning"}`}>
                      {STATUS_LABELS[b.status] || b.status}
                    </span>
                  </div>
                  <div className="mt-1 flex items-center justify-between gap-2">
                    <p className="flex items-center gap-1 text-[10px] text-muted-foreground"><Clock className="h-2.5 w-2.5"/>{fmtTime(b.startTime)} → {fmtTime(b.endTime)}</p>
                    <span className="shrink-0 rounded bg-secondary px-1.5 py-0.5 text-[10px] font-semibold text-foreground/70">{b.receiptCode}</span>
                  </div>
                  {b.status !== "cancelled" && (<button type="button" onClick={() => cancelBooking(b.id)} className="mt-1.5 flex w-full items-center justify-center gap-1 rounded-md border border-destructive/40 py-1 text-[10px] font-medium text-destructive hover:bg-destructive/10">
                      <X className="h-2.5 w-2.5"/> Huỷ lịch
                    </button>)}
                </div>))}
              {activeBookings.length === 0 && <p className="py-1 text-center text-[10px] text-muted-foreground/60">Không có lịch đặt sắp tới.</p>}
              {pastBookings.length > 0 && (<details className="text-[10px] text-muted-foreground">
                  <summary className="cursor-pointer select-none py-1">Đã kết thúc / đã huỷ ({pastBookings.length})</summary>
                  <div className="mt-1 space-y-1">
                    {pastBookings.slice(0, 20).map((b) => (<div key={b.id} className="flex items-center justify-between gap-2 rounded border border-border/60 px-2 py-1">
                        <span className="truncate">{b.equipmentName} · {b.labName || b.labId}</span>
                        <span className={`shrink-0 ${b.status === "cancelled" ? "text-destructive" : "text-success"}`}>{STATUS_LABELS[b.status] || b.status}</span>
                      </div>))}
                  </div>
                </details>)}
            </div>)}
        </div>)}

      {bookingLab ? (<div className="card-surface p-3">
          <div className="mb-2 flex items-start justify-between gap-2">
            <div className="min-w-0">
              <p className="truncate text-xs font-semibold text-foreground">{bookingLab.name}</p>
              <p className="mt-0.5 flex items-center gap-1 text-[11px] text-muted-foreground">
                <MonitorSmartphone className="h-3 w-3"/> {equipment}
              </p>
            </div>
            <button onClick={() => setBookingLab(null)} className="rounded p-1 text-muted-foreground hover:bg-muted/50" title="Hủy">
              <X className="h-3 w-3"/>
            </button>
          </div>
          <div className="grid grid-cols-2 gap-2">
            <div>
              <label className="mb-1 block text-[10px] font-medium text-muted-foreground">Ngày</label>
              <input type="date" value={date} onChange={(e) => setDate(e.target.value)} className="h-9 w-full rounded-lg border border-border bg-background px-2 text-xs outline-none focus:border-primary"/>
            </div>
            <div>
              <label className="mb-1 block text-[10px] font-medium text-muted-foreground">Giờ nhận</label>
              <input type="time" value={time} onChange={(e) => setTime(e.target.value)} className="h-9 w-full rounded-lg border border-border bg-background px-2 text-xs outline-none focus:border-primary"/>
            </div>
          </div>
          <div className="mt-2">
            <label className="mb-1 block text-[10px] font-medium text-muted-foreground">Thời gian sử dụng</label>
            <select value={duration} onChange={(e) => setDuration(e.target.value)} className="form-select w-full form-select-compact">
              <option value="1">1 giờ</option>
              <option value="2">2 giờ</option>
              <option value="4">4 giờ</option>
            </select>
          </div>
          <button onClick={handleBook} disabled={booking} className="mt-2 flex w-full items-center justify-center gap-1.5 rounded-lg bg-primary py-2 text-xs font-semibold text-primary-foreground hover:bg-primary/90 disabled:opacity-60">
            {booking ? <Loader2 className="h-3 w-3 animate-spin"/> : <Calendar className="h-3 w-3"/>}
            Xác nhận đặt lịch
          </button>
          <p className="mt-1.5 flex items-center justify-center gap-1 text-[10px] text-muted-foreground">
            <ShieldCheck className="h-3 w-3 text-primary"/> Kiểm tra trùng lịch theo phòng lab
          </p>
        </div>) : (<>
          {loading && labs.length === 0 ? (<div className="flex items-center justify-center gap-2 py-6 text-xs text-muted-foreground">
              <Loader2 className="h-4 w-4 animate-spin"/> Đang tải...
            </div>) : filtered.length === 0 ? (<p className="py-4 text-xs text-muted-foreground/60">Không tìm thấy phòng Lab STEM nào phù hợp.</p>) : (<div className="space-y-1">
              {visibleLabs.map((lab) => (<div key={lab.id} className="rounded-lg border border-border p-2 text-xs transition-colors hover:bg-muted/30">
                  <div className="flex items-start justify-between gap-2">
                    <button type="button" onClick={() => {
                        const c = labCoords(lab);
                        if (c)
                            focusLab(c[0], c[1]);
                    }} className="min-w-0 flex-1 text-left">
                      <div className="flex items-center gap-1.5 font-medium text-foreground">
                        <CheckCircle2 className="h-3 w-3 shrink-0 text-accent"/>
                        <span className="truncate">{lab.name}</span>
                      </div>
                      <p className="mt-0.5 flex items-center gap-1 text-[10px] text-muted-foreground/70">
                        <MapPin className="h-2.5 w-2.5 shrink-0 text-primary"/>
                        <span className="truncate">{labAddress(lab)}</span>
                      </p>
                    </button>
                    <BookmarkButton targetType="stem_lab" targetId={lab.id} size="sm"/>
                  </div>
                  <div className="mt-1.5 flex flex-wrap gap-1">
                    {(lab.equipment?.length ? lab.equipment.slice(0, 3) : []).map((eq, eqIdx) => (<button key={`${eq}-${eqIdx}`} type="button" onClick={() => openBooking(lab, eq)} className="inline-flex max-w-full items-center gap-1 truncate rounded-md border border-border bg-muted/60 px-2 py-0.5 text-[10px] font-medium transition-colors hover:bg-primary hover:text-primary-foreground" title={`Đặt ${eq}`}>
                        <MonitorSmartphone className="h-2.5 w-2.5 shrink-0"/>
                        <span className="truncate">{eq}</span>
                      </button>))}
                    {!lab.equipment?.length && (<span className="inline-flex items-center rounded-md border border-border px-2 py-0.5 text-[10px] italic text-muted-foreground/60">Chưa khai báo thiết bị</span>)}
                  </div>
                </div>))}
              {filtered.length > visibleCount ? (<button type="button" onClick={() => setVisibleCount((c) => c + 50)} className="w-full rounded-lg border border-border/70 bg-muted/30 py-2 text-xs font-medium text-foreground/70 transition-colors hover:bg-muted/60 hover:text-foreground">{`Hiện thêm ${Math.min(50, filtered.length - visibleCount)} phòng lab (còn ${filtered.length - visibleCount})`}</button>) : filtered.length > 30 ? (<p className="py-1 text-center text-[10px] text-muted-foreground/60">{`Đã hiện tất cả ${filtered.length} phòng lab`}</p>) : null}
            </div>)}
        </>)}

      {error && (<div className="flex items-center gap-1.5 rounded-lg bg-muted/10 p-2 text-xs text-muted-foreground/60">
          <AlertCircle className="h-3 w-3"/>
          {error}
        </div>)}
    </div>);
}
function StemOverlay({ result }: ToolOverlayProps) {
    const labs: StemLab[] = Array.isArray(result) ? result : [];
    return (<>
      <MapBridge />
      {labs.map((lab) => {
            const coords = labCoords(lab);
            if (!coords)
                return null;
            const [lat, lng] = coords;
            return (<React.Fragment key={lab.id}>
            <Circle center={[lat, lng]} radius={200} pathOptions={{
                    color: "#f43f5e",
                    fillColor: "#f43f5e",
                    fillOpacity: 0.07,
                    weight: 1.5,
                    dashArray: "5 3",
                }}/>
            <Marker position={[lat, lng]} icon={createPinIcon("stem_poi")}>
              <Tooltip direction="top" offset={[0, -30]} opacity={1} className="stem-tooltip">
                <div className="flex items-center gap-1.5 text-xs">
                  <Atom className="h-3 w-3 text-destructive"/>
                  <span className="font-bold">{lab.name}</span>
                </div>
              </Tooltip>
              <Popup>
                <div className="max-w-xs space-y-1">
                  <div className="text-sm font-medium">{lab.name}</div>
                  {labAddress(lab) && (<p className="flex items-center gap-1 text-xs text-muted-foreground/70">
                      <MapPin className="h-3 w-3"/> {labAddress(lab)}
                    </p>)}
                  {lab.description && <p className="line-clamp-3 text-xs text-muted-foreground/70">{lab.description}</p>}
                  {lab.equipment?.length > 0 && (<div className="flex flex-wrap gap-1 pt-1">
                      {lab.equipment.slice(0, 4).map((eq) => (<span key={eq} className="rounded border border-border bg-muted/50 px-1.5 py-0.5 text-[10px]">
                          {eq}
                        </span>))}
                    </div>)}
                  <div className="border-t border-border pt-1">
                    <BookmarkButton targetType="stem_lab" targetId={lab.id} size="sm" showLabel/>
                  </div>
                </div>
              </Popup>
            </Marker>
          </React.Fragment>);
        })}
    </>);
}
const StemTool = {
    id: "stem",
    label: "STEM Lab",
    longLabel: "Phòng Lab STEM",
    icon: Atom,
    description: "Tìm phòng lab STEM và đặt thiết bị ngay trên bản đồ.",
    longDescription: "Hiển thị phòng lab STEM đối tác, danh sách thiết bị và đặt lịch sử dụng ngay trong panel bản đồ.",
    authRequired: false,
    hideBaseLayers: false,
    Panel: StemPanel,
    Overlay: StemOverlay,
};
export { StemPanel, StemOverlay };
export default StemTool;