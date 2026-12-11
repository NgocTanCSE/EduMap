// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { NextRequest, NextResponse } from 'next/server';
import { getBackendUrl } from '@/src/lib/api-config';
import { unwrapApiResponse } from '@/src/lib/api-utils';
import { bboxFromParams } from '@/src/lib/map-constants';
export async function GET(req: NextRequest) {
    const sp = req.nextUrl.searchParams;
    const category = sp.get('category');
    const { minLat, maxLat, minLng, maxLng } = bboxFromParams(sp);
    const authHeader = req.headers.get('Authorization');
    const headers: Record<string, string> = { 'Content-Type': 'application/json' };
    if (authHeader)
        headers['Authorization'] = authHeader;
    const burl = new URL(`${getBackendUrl()}/map/pois`);
    if (category && category !== 'all')
        burl.searchParams.set('category', category);
    burl.searchParams.set('minLat', String(minLat));
    burl.searchParams.set('maxLat', String(maxLat));
    burl.searchParams.set('minLng', String(minLng));
    burl.searchParams.set('maxLng', String(maxLng));
    for (let attempt = 0; attempt < 3; attempt++) {
        try {
            const bres = await fetch(burl.toString(), {
                headers,
                cache: 'no-store',
                signal: AbortSignal.timeout(20_000),
            });
            if (bres.ok) {
                const bjson = await bres.json();
                const payload = unwrapApiResponse<any>(bjson);
                const list = Array.isArray(payload) ? payload : Array.isArray(payload?.items) ? payload.items : [];
                const items = list.filter((p: any) => Number.isFinite(Number(p.lat)) && Number.isFinite(Number(p.lng))).slice(0, 5000);
                return NextResponse.json({ data: items });
            }
            if (bres.status < 500)
                return NextResponse.json({ data: [] });
        }
        catch (error) {
            console.error(`[api/map/pois] attempt ${attempt + 1} failed:`, error);
        }
        if (attempt < 2)
            await new Promise((resolve) => setTimeout(resolve, 1200 * (attempt + 1)));
    }
    return NextResponse.json({ data: [], message: 'Không tải được dữ liệu bản đồ' }, { status: 502 });
}
export async function POST(req: NextRequest) {
    const authHeader = req.headers.get('Authorization');
    const body = await req.json();
    const headers: Record<string, string> = { 'Content-Type': 'application/json' };
    if (authHeader)
        headers['Authorization'] = authHeader;
    try {
        const response = await fetch(`${getBackendUrl()}/map/pois`, {
            method: 'POST',
            headers,
            body: JSON.stringify(body),
        });
        if (!response.ok) {
            const errorText = await response.text();
            return NextResponse.json({ message: 'Không thể tạo điểm địa lý mới' }, { status: response.status });
        }
        const data = await response.json();
        return NextResponse.json(unwrapApiResponse(data));
    }
    catch (error) {
        return NextResponse.json({ message: 'Lỗi kết nối tới dịch vụ bản đồ' }, { status: 500 });
    }
}
export const dynamic = 'force-dynamic';
