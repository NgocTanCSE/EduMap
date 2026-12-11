"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { Clock, ExternalLink, Globe, MapPin, Navigation, Phone, Star, X } from "lucide-react";
import { BookmarkButton } from "@/components/ui/BookmarkButton";
import { getPinTheme, PIN_LEGEND } from "@/components/map/pin-themes";
import type { FeaturedPin } from "@/components/map/FeaturedPinsLayer";
interface FeaturedPinCardProps {
    pin: FeaturedPin;
    onClose: () => void;
    onGo: (href: string) => void;
    onOpenTool?: (toolId: string) => void;
    onRoute?: (pin: FeaturedPin) => void;
}
const MAP_TOOL_FOR_CATEGORY: Record<string, string> = {
    wifi: "wifi",
    green: "green",
    stem: "stem",
    summer: "summer",
    donate: "donate",
    market: "market",
};
export function FeaturedPinCard({ pin, onClose, onGo, onOpenTool, onRoute }: FeaturedPinCardProps) {
    const cat = (pin.category || "default").toLowerCase();
    const theme = getPinTheme(cat);
    const CatIcon = theme.icon;
    const catColor = theme.color;
    const catLabel = PIN_LEGEND.find((item) => item.category === cat)?.label || pin.category;
    const phoneDigits = (pin.phone || "").replace(/[^\d]/g, "");
    const telHref = phoneDigits.length >= 6 ? `tel:${(pin.phone || "").replace(/[^\d+]/g, "")}` : null;
    const siteHref = pin.website && /^https?:\/\//i.test(pin.website) ? pin.website : null;
    const hours = (pin.openingHours || "").trim();
    return (<div className="card-surface p-3">
      <div className="flex items-start justify-between gap-2 mb-2">
        <div className="flex items-center gap-2 min-w-0">
          <div className={`w-8 h-8 rounded-lg bg-muted/20 flex items-center justify-center shrink-0 ${catColor}`}>
            <CatIcon className="w-4 h-4"/>
          </div>
          <div className="min-w-0">
            <span className={`text-[10px] px-1.5 py-0.5 rounded-full font-medium ${catColor} bg-muted/20`}>
              {catLabel}
            </span>
            <h3 className="font-medium text-foreground text-sm leading-tight truncate mt-0.5">
              {pin.name}
            </h3>
          </div>
        </div>
        <button onClick={onClose} aria-label="Đóng" className="p-1 rounded-lg hover:bg-muted/50 text-muted-foreground/60 shrink-0">
          <X className="w-3 h-3"/>
        </button>
      </div>

      <div className="flex items-start gap-1.5 text-xs text-muted-foreground/70 mb-2">
        <MapPin className="w-3 h-3 mt-0.5 text-primary flex-shrink-0"/>
        <span>{pin.address || `Vĩ độ ${pin.lat?.toFixed(4)}, kinh độ ${pin.lng?.toFixed(4)}`}</span>
      </div>

      {pin.description && (<p className="text-xs text-muted-foreground/80 leading-relaxed mb-2 line-clamp-3">
          {pin.description}
        </p>)}

      {(hours || telHref || siteHref) && (<div className="space-y-1 mb-2 text-xs text-muted-foreground/75">
          {hours && (<p className="flex items-start gap-1.5">
              <Clock aria-hidden="true" className="w-3 h-3 mt-0.5 shrink-0"/>
              <span className="min-w-0">Mở cửa {hours}</span>
            </p>)}
          {telHref && (<a href={telHref} className="flex items-center gap-1.5 text-primary hover:underline">
              <Phone aria-hidden="true" className="w-3 h-3 shrink-0"/>
              <span className="min-w-0">{pin.phone}</span>
            </a>)}
          {siteHref && (<a href={siteHref} target="_blank" rel="noopener noreferrer" className="flex items-center gap-1.5 text-primary hover:underline">
              <Globe aria-hidden="true" className="w-3 h-3 shrink-0"/>
              <span className="min-w-0 truncate">{siteHref.replace(/^https?:\/\/(www\.)?/i, "").replace(/\/$/, "")}</span>
            </a>)}
        </div>)}

      <div className="grid grid-cols-2 gap-2 mb-2">
        {Number(pin.current_amount) > 0 && Number(pin.target_amount) > 0 && (<div className="p-2 rounded-lg bg-destructive/20 border border-destructive/20">
            <div className="font-bold text-xs text-destructive">
              {Math.min(100, Math.round((Number(pin.current_amount) / Number(pin.target_amount)) * 100))}%
            </div>
            <div className="text-[10px] text-muted-foreground/70">
              {Number(pin.current_amount).toLocaleString()}₫ / {Number(pin.target_amount).toLocaleString()}₫
            </div>
          </div>)}
      </div>

      {pin.is_verified && (<div className="flex items-center gap-1.5 text-[10px] text-success mb-2">
          <Star className="w-3 h-3 fill-current"/>
          <span>Đã đối chiếu OSM và Wikidata</span>
        </div>)}

      <div className="flex items-center justify-between gap-2 pt-2 border-t border-border">
        <BookmarkButton targetType="featured_pin" targetId={pin.id} size="sm" showLabel className="text-xs"/>
        <div className="flex items-center gap-1.5">
          {onRoute && (<button onClick={() => onRoute(pin)} className="inline-flex items-center justify-center gap-1.5 px-2.5 py-1.5 rounded-lg border border-border text-xs font-medium text-foreground hover:bg-muted/40 transition-colors">
              <Navigation className="w-3 h-3"/>
              Chỉ đường
            </button>)}
          {MAP_TOOL_FOR_CATEGORY[cat] && onOpenTool ? (<button onClick={() => onOpenTool(MAP_TOOL_FOR_CATEGORY[cat])} className="inline-flex items-center justify-center gap-1.5 px-3 py-1.5 rounded-lg bg-primary text-primary-foreground text-xs font-medium hover:bg-primary/90 transition-colors">
              <CatIcon className="w-3 h-3"/>
              Xem trên bản đồ
            </button>) : (<button onClick={() => onGo(pin.featureLink)} className="inline-flex items-center justify-center gap-1.5 px-3 py-1.5 rounded-lg bg-primary text-primary-foreground text-xs font-medium hover:bg-primary/90 transition-colors">
              <ExternalLink className="w-3 h-3"/>
              Mở trang {catLabel.toLowerCase()}
            </button>)}
        </div>
      </div>
    </div>);
}