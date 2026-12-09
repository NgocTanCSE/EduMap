"use client";
import React, { useState } from "react";
import { Navigation, ShieldCheck } from "lucide-react";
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

function AmenityLabel({ icon, label }: {
    icon: string;
    label: string;
}) {
    return (<span className="flex items-center gap-1 text-[11px] text-muted-foreground/80">
      <span aria-hidden="true">{icon.replace(/[{}]/g, "")}</span>
      <span className="truncate">{label}</span>
    </span>);
}

export function MapPopupContent({ title, address, description, photos, sourceUrl, amenities, nearbyPoints, showNearby = false, onRouteNearby, onRouteHere, showVerified = false, facilityIcons, poiId, }: MapPopupContentProps) {
    const [expanded, setExpanded] = useState(false);
    const nearby = showNearby && nearbyPoints ? nearbyPoints : [];
    const shown = expanded ? nearby : nearby.slice(0, NEARBY_PREVIEW);
    const hasActions = !!onRouteHere;
    const photo = photos?.find((url) => typeof url === "string" && url.startsWith("http"));

    return (<div className="map-popup w-[260px] bg-card font-sans text-foreground">
      {photo && (<img src={photo} alt={title} loading="lazy" className="mb-2 h-24 w-full rounded-md object-cover" onError={(e) => { e.currentTarget.style.display = "none"; }}/>)}

      <h4 className="mb-0.5 text-sm font-bold leading-snug text-foreground">
        {title}
      </h4>

      {address && (<p className="mb-1.5 text-[11px] leading-snug text-muted-foreground/70">
          {address}
        </p>)}

      {amenities && amenities.length > 0 && (<div className="mb-1.5 flex flex-wrap items-center gap-x-2 gap-y-1">
          {amenities.slice(0, 3).map((a) => (<AmenityLabel key={a.icon} icon={a.icon} label={a.label}/>))}
        </div>)}

      {description && (<p className="mb-1.5 line-clamp-2 text-[11px] leading-snug text-muted-foreground/75" title={description}>
          {description}
        </p>)}

      {nearby.length > 0 && (<div className="mt-1.5 border-t border-border pt-1.5">
          <div className="mb-1 flex items-center justify-between">
            <p className="text-[10px] font-semibold uppercase tracking-wide text-muted-foreground/70">
              Gần đây
            </p>
            {nearby.length > NEARBY_PREVIEW && (<button type="button" onClick={(e) => {
                    e.preventDefault();
                    e.stopPropagation();
                    setExpanded((v) => !v);
                }} className="text-[10px] font-semibold text-primary hover:underline">
                {expanded ? "Thu gọn" : `+${nearby.length - NEARBY_PREVIEW}`}
              </button>)}
          </div>
          <ul className="space-y-0.5">
            {shown.map((f) => {
                const Fi = facilityIcons?.[f.category] ?? f.icon;
                return (<li key={f.id} className="flex items-center justify-between gap-1 text-[11px] leading-snug text-muted-foreground/75">
                  <span className="flex min-w-0 items-center gap-1">
                    {Fi && React.createElement(Fi, { className: "h-3 w-3 shrink-0 text-accent" })}
                    <span className="truncate">{f.name}</span>
                  </span>
                  {onRouteNearby && (<button type="button" aria-label={`Chỉ đường tới ${f.name}`} onClick={(e) => {
                        e.preventDefault();
                        e.stopPropagation();
                        onRouteNearby(f);
                    }} className="shrink-0 font-semibold text-accent hover:underline">
                      Đến
                    </button>)}
                </li>);
            })}
          </ul>
        </div>)}

      <div className="mt-1.5 flex items-center justify-between gap-2 border-t border-border pt-1.5">
        <div className="flex min-w-0 items-center gap-1.5">
          {showVerified && (<span className="flex items-center gap-0.5 text-[10px] font-bold uppercase tracking-wide text-accent">
              <ShieldCheck className="h-3 w-3"/>
              Đã xác minh
            </span>)}
          {sourceUrl && (<a href={sourceUrl} target="_blank" rel="noopener noreferrer" onClick={(e) => e.stopPropagation()} className="truncate text-[10px] font-medium text-muted-foreground/70 hover:text-foreground hover:underline">
              Nguồn ↗
            </a>)}
        </div>
        <div className="flex shrink-0 items-center gap-1">
          {poiId && (<BookmarkButton targetType="poi" targetId={poiId} size="sm" className="h-6 w-6 p-0"/>)}
          {hasActions && (<button type="button" onClick={(e) => {
                    e.preventDefault();
                    e.stopPropagation();
                    onRouteHere?.();
                }} className="inline-flex items-center gap-1 rounded-md bg-primary px-2 py-1 text-[11px] font-bold text-primary-foreground transition-colors hover:bg-primary/85">
              <Navigation className="h-3 w-3"/>
              Dẫn đường
            </button>)}
        </div>
      </div>
    </div>);
}
