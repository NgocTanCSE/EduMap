"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { Marker, Tooltip, useMap } from "react-leaflet";
import MarkerClusterGroup from "react-leaflet-cluster";
import { createPinIcon, createClusterIcon, type PinBadge } from "./PinTheme";
export interface FeaturedPin {
    id: string;
    name: string;
    category: string;
    lat: number;
    lng: number;
    description?: string;
    address?: string;
    featureLink: string;
    icon_variant?: string;
    is_verified?: boolean;
    current_amount?: number;
    target_amount?: number;
    status?: string;
    website?: string | null;
    phone?: string | null;
    openingHours?: string | null;
}
export interface FeaturedPinsLayerProps {
    pins: FeaturedPin[];
    visible?: boolean;
    visibleCategories?: Set<string>;
    hiddenCategories?: Set<string>;
    onPinClick?: (pin: FeaturedPin) => void;
    getBadge?: (pin: FeaturedPin) => PinBadge | undefined;
    showTooltips?: boolean;
}
function defaultBadge(pin: FeaturedPin): PinBadge | undefined {
    const cat = pin.category.toLowerCase();
    if (pin.is_verified)
        return { type: "verified" };
    if (cat === "donate" && pin.target_amount && pin.current_amount) {
        const pct = Math.round((pin.current_amount / pin.target_amount) * 100);
        return { type: "progress", value: pct };
    }
    return undefined;
}
export function FeaturedPinsLayer({ pins, visible = true, visibleCategories, hiddenCategories, onPinClick, getBadge, showTooltips = true, }: FeaturedPinsLayerProps) {
    const map = useMap();
    const badgeResolver = getBadge || defaultBadge;
    if (!visible || !pins.length)
        return null;
    const filtered = pins.filter((p) => {
        if (!Number.isFinite(Number(p.lat)) || !Number.isFinite(Number(p.lng)))
            return false;
        if (hiddenCategories && hiddenCategories.has(p.category))
            return false;
        if (visibleCategories && !visibleCategories.has(p.category))
            return false;
        return true;
    });
    if (filtered.length === 0)
        return null;
    return (<MarkerClusterGroup chunkedLoading disableClusteringAtZoom={16} iconCreateFunction={(cluster: {
            getChildCount: () => number;
        }) => {
            const count = cluster.getChildCount();
            return createClusterIcon(count);
        }}>
      {filtered.map((pin) => {
            const lat = Number(pin.lat);
            const lng = Number(pin.lng);
            const badge = badgeResolver(pin);
            const icon = createPinIcon(pin.category, badge);
            return (<Marker key={pin.id} position={[lat, lng]} icon={icon} eventHandlers={{
                    click: (e) => {
                        e.originalEvent?.stopPropagation?.();
                        if (onPinClick)
                            onPinClick(pin);

                        if (!map.getBounds().pad(-0.12).contains([lat, lng])) {
                            map.panTo([lat, lng], { animate: true, duration: 0.4 });
                        }
                    },
                }}>
            {showTooltips && (<Tooltip direction="top" offset={[0, -30]} opacity={1} className="pin-tooltip">
                <span className="font-bold text-xs text-foreground">{pin.name}</span>
              </Tooltip>)}
          </Marker>);
        })}
    </MarkerClusterGroup>);
}
export type { PinBadge };
