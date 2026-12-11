// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

export const MAP_TILE_STYLE = 'voyager';

export const MAP_TILE_SUBDOMAINS: string = 'abcd';

export function getTileUrl(): string {
    const key = process.env.NEXT_PUBLIC_CARTO_API_KEY;
    if (key) {

        return `https://{s}.basemaps.cartocdn.com/rastertiles/${MAP_TILE_STYLE}/{z}/{x}/{y}{r}.png?key=${key}`;
    }

    return `https://{s}.basemaps.cartocdn.com/rastertiles/${MAP_TILE_STYLE}/{z}/{x}/{y}.png`;
}

export function getTileAttribution(): string {
    return '© <a href="https://carto.com/attribution/">CARTO</a> contributors';
}

export const DEFAULT_CATEGORIES = [
    'university', 'school', 'library', 'wifi', 'cafe',
    'restaurant', 'park', 'green', 'market', 'convenience',
];

export const DEFAULT_BBOX = { minLat: 10.8, maxLat: 11.2, minLng: 106.5, maxLng: 107.0 };

export function bboxFromParams(sp: URLSearchParams) {
    const minLat = sp.get('minLat');
    const maxLat = sp.get('maxLat');
    const minLng = sp.get('minLng');
    const maxLng = sp.get('maxLng');
    if (minLat && maxLat && minLng && maxLng) {
        return { minLat: +minLat, maxLat: +maxLat, minLng: +minLng, maxLng: +maxLng };
    }
    return DEFAULT_BBOX;
}
