// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

export interface NeighborBoundary {
    type: 'FeatureCollection';
    features: Array<{
        type: 'Feature';
        properties: { name: string; isFocus: false };
        geometry: { type: string; coordinates: unknown };
    }>;
}

export interface FocusBoundary {
    type: 'FeatureCollection';
    features: Array<{
        type: 'Feature';
        properties: { name: string; isFocus: true; parts: string[] };
        geometry: { type: 'MultiPolygon'; coordinates: unknown };
    }>;
}

export const DONG_NAI_BBOX = {
    minLat: 10.3268,
    minLng: 106.3629,
    maxLat: 11.5476,
    maxLng: 107.5524,
} as const;

export const DONG_NAI_CENTER: [number, number] = [10.9372, 106.9577];

export const DONG_NAI_DEFAULT_ZOOM = 10;

export const DONG_NAI_FIT_PADDING = 0.02;

export const DONG_NAI_MAX_BOUNDS: [[number, number], [number, number]] = [
    [DONG_NAI_BBOX.minLat - 0.12, DONG_NAI_BBOX.minLng - 0.12],
    [DONG_NAI_BBOX.maxLat + 0.12, DONG_NAI_BBOX.maxLng + 0.12],
];

export function isInsideDongNai(lat: number, lng: number): boolean {
    return (
        lat >= DONG_NAI_BBOX.minLat &&
        lat <= DONG_NAI_BBOX.maxLat &&
        lng >= DONG_NAI_BBOX.minLng &&
        lng <= DONG_NAI_BBOX.maxLng
    );
}

export const DONG_NAI_FOCUS_URL = '/geo/dong-nai-focus.json';
export const DONG_NAI_NEIGHBORS_URL = '/geo/dong-nai-neighbors.json';
