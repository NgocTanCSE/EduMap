// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { NextRequest, NextResponse } from 'next/server';
import { getBackendUrl } from '@/src/lib/api-config';
import { unwrapApiResponse } from '@/src/lib/api-utils';
export async function GET(req: NextRequest) {
    const authHeader = req.headers.get('Authorization');
    const headers: Record<string, string> = { 'Content-Type': 'application/json' };
    if (authHeader)
        headers['Authorization'] = authHeader;
    const { searchParams } = new URL(req.url);
    const qs = searchParams.toString();
    const backendUrl = `${getBackendUrl()}/impact-match/needs${qs ? `?${qs}` : ''}`;
    try {
        const response = await fetch(backendUrl, {
            method: 'GET',
            headers,
        });
        if (!response.ok) {
            const errorText = await response.text();
            console.error('Backend error:', errorText);
            return NextResponse.json({ message: 'Không thể lấy danh sách nhu cầu' }, { status: response.status });
        }
        const data = await response.json();
        return NextResponse.json(unwrapApiResponse(data));
    }
    catch (error) {
        console.error('API Route Error:', error);
        return NextResponse.json({ message: 'Lỗi kết nối tới backend' }, { status: 500 });
    }
}
export async function POST(req: NextRequest) {
    const authHeader = req.headers.get('Authorization');
    const headers: Record<string, string> = { 'Content-Type': 'application/json' };
    if (authHeader)
        headers['Authorization'] = authHeader;
    try {
        const body = await req.json();
        const response = await fetch(`${getBackendUrl()}/impact-match/needs`, {
            method: 'POST',
            headers,
            body: JSON.stringify(body),
        });
        if (!response.ok) {
            const errorText = await response.text();
            console.error('Backend error:', errorText);
            return NextResponse.json({ message: 'Không thể tạo nhu cầu' }, { status: response.status });
        }
        const data = await response.json();
        return NextResponse.json(unwrapApiResponse(data));
    }
    catch (error) {
        console.error('API Route Error:', error);
        return NextResponse.json({ message: 'Lỗi kết nối tới backend' }, { status: 500 });
    }
}
export const dynamic = 'force-dynamic';

export async function DELETE(req: NextRequest) {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
        return NextResponse.json({ message: 'Bạn cần đăng nhập để xoá nhu cầu.' }, { status: 401 });
    }
    const id = req.nextUrl.searchParams.get('id') || req.nextUrl.pathname.split('/').filter(Boolean).pop();
    if (!id) {
        return NextResponse.json({ message: 'Thiếu mã nhu cầu.' }, { status: 400 });
    }
    try {
        const response = await fetch(`${getBackendUrl()}/impact-match/needs/${encodeURIComponent(id)}`, {
            method: 'DELETE',
            headers: { 'Content-Type': 'application/json', 'Authorization': authHeader },
        });
        const data = await response.json().catch(() => null);
        if (!response.ok) {
            return NextResponse.json({ message: (data as any)?.message || 'Không xoá được nhu cầu' }, { status: response.status });
        }
        return NextResponse.json(unwrapApiResponse(data));
    }
    catch (error) {
        console.error('API Route Error:', error);
        return NextResponse.json({ message: 'Lỗi kết nối tới backend' }, { status: 500 });
    }
}
