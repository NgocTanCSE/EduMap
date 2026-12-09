"use client";
import React, { useState } from "react";
import { MapPin, Navigation, ShieldCheck } from "lucide-react";
import { BookmarkButton } from "@/components/ui/BookmarkButton";

export interface PoiAmenity {
    icon: string;
    label: string;
}

export interface NearbyFacility {
    id: string;
    name: string;
    category: string;
    lat: number;
    lng: number;
    icon?: React.ComponentType<{
        className?: string;
    }>;
}

export interface MapPopupContentProps {
    title: string;
    address?: string;
    description?: string;
    photos?: string[];
    /** Nguồn của POI. Không render trong popup (đã bỏ theo yêu cầu chủ repo). */
    sourceUrl?: string;
    amenities?: PoiAmenity[];
    nearbyPoints?: NearbyFacility[];
    showNearby?: boolean;
    onRouteNearby?: (p: NearbyFacility) => void;
    onRouteHere?: () => void;
    showVerified?: boolean;
    facilityIcons?: Record<string, React.ComponentType<{
        className?: string;
    }>>;
    poiId?: string;
}

/** Số tiện ích hiện trước khi phải bấm "xem thêm" — popup Leaflet rất hẹp. */
const NEARBY_PREVIEW = 3;

export function MapPopupContent({ title, address, description, photos, amenities, nearbyPoints, showNearby = false, onRouteNearby, onRouteHere, showVerified = false, facilityIcons, poiId, }: MapPopupContentProps) {
    const [expanded, setExpanded] = useState(false);
    const nearby = showNearby && nearbyPoints ? nearbyPoints : [];
    const shown = expanded ? nearby : nearby.slice(0, NEARBY_PREVIEW);
    const photo = photos?.find((url) => typeof url === "string" && url.startsWith("http"));

    return (<div className="map-popup w-[248px] font-sans text-foreground">
      {photo && (<div className="relative -mx-0.5 mb-2">
          <img src={photo} alt={title} loading="lazy" className="h-20 w-full rounded-lg border border-border object-cover" onError={(e) => { e.currentTarget.parentElement!.style.display = "none"; }}/>
        </div>)}

      <div className="flex items-start justify-between gap-1.5">
        <h4 className="min-w-0 flex-1 text-[13px] font-semibold leading-snug text-foreground">
          {title}
        </h4>
        {showVerified && (<ShieldCheck aria-label="Đã xác minh" className="mt-0.5 h-3.5 w-3.5 shrink-0 text-accent"/>)}
      </div>

      {address && (<p className="mt-1 flex items-start gap-1 text-[11px] leading-snug text-muted-foreground/70">
          <MapPin aria-hidden="true" className="mt-[1px] h-3 w-3 shrink-0"/>
          <span className="min-w-0">{address}</span>
        </p>)}

      {amenities && amenities.length > 0 && (<div className="mt-1.5 flex flex-wrap items-center gap-x-2 gap-y-1">
          {amenities.slice(0, 3).map((a) => (<span key={a.icon} className="flex items-center gap-1 rounded bg-muted/50 px-1.5 py-0.5 text-[10px] text-foreground/70">
              <span aria-hidden="true">{a.icon.replace(/[{}]/g, "")}</span>
              <span className="truncate">{a.label}</span>
            </span>))}
        </div>)}

      {description && (<p className="mt-1.5 line-clamp-2 text-[11px] leading-relaxed text-muted-foreground/75">
          {description}
        </p>)}

      {nearby.length > 0 && (<div className="mt-2 rounded-lg border border-border/70 bg-muted/30 p-1.5">
          <div className="mb-1 flex items-center justify-between px-0.5">
            <p className="text-[10px] font-semibold uppercase tracking-wide text-muted-foreground/70">
              Gần đây
            </p>
            {nearby.length > NEARBY_PREVIEW && (<button type="button" onClick={(e) => {
                    e.preventDefault();
                    e.stopPropagation();
                    setExpanded((v) => !v);
                }} className="rounded px-1 text-[10px] font-bold text-primary hover:bg-primary/10">
                {expanded ? "Thu gọn" : `+${nearby.length - NEARBY_PREVIEW}`}
              </button>)}
          </div>
          <ul className="space-y-0.5">
            {shown.map((f) => {
                const Fi = facilityIcons?.[f.category] ?? f.icon;
                return (<li key={f.id} className="group flex items-center justify-between gap-1 rounded px-0.5 py-0.5 text-[11px] leading-snug hover:bg-card">
                  <span className="flex min-w-0 items-center gap-1 text-foreground/75">
                    {Fi && React.createElement(Fi, { className: "h-3 w-3 shrink-0 text-accent" })}
                    <span className="truncate">{f.name}</span>
                  </span>
                  {onRouteNearby && (<button type="button" aria-label={`Chỉ đường tới ${f.name}`} onClick={(e) => {
                        e.preventDefault();
                        e.stopPropagation();
                        onRouteNearby(f);
                    }} className="shrink-0 rounded px-1 text-[10px] font-semibold text-muted-foreground/60 transition-colors hover:text-primary">
                      Đến
                    </button>)}
                </li>);
            })}
          </ul>
        </div>)}

      <div className="mt-2 flex items-center justify-end gap-1 border-t border-border pt-2">
        {poiId && (<BookmarkButton targetType="poi" targetId={poiId} size="sm" className="h-7 w-7 p-0"/>)}
        {onRouteHere && (<button type="button" onClick={(e) => {
                    e.preventDefault();
                    e.stopPropagation();
                    onRouteHere();
                }} className="inline-flex items-center gap-1 rounded-md bg-primary px-2.5 py-1.5 text-[11px] font-bold text-primary-foreground transition-colors hover:bg-primary/85">
            <Navigation className="h-3 w-3"/>
            Dẫn đường
          </button>)}
      </div>
    </div>);
}
