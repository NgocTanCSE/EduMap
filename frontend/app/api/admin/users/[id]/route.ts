// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { NextRequest, NextResponse } from 'next/server';
import { getBackendUrl } from '@/src/lib/api-config';
import { unwrapApiResponse } from '@/src/lib/api-utils';

export async function GET(req: NextRequest, { params }: { params: { id: string } }) {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
        return NextResponse.json({ message: 'Bạn cần đăng nhập.' }, { status: 401 });
    }
    try {
        const response = await fetch(`${getBackendUrl()}/admin/users/${encodeURIComponent(params.id)}`, {
            headers: { 'Content-Type': 'application/json', 'Authorization': authHeader },
        });
        const data = await response.json().catch(() => null);
        if (!response.ok) {
            return NextResponse.json({ message: (data as any)?.message || 'Không tải được người dùng' }, { status: response.status });
        }
        return NextResponse.json(unwrapApiResponse(data));
    }
    catch (error) {
        console.error('API Route Error:', error);
        return NextResponse.json({ message: 'Lỗi kết nối tới dịch vụ admin' }, { status: 500 });
    }
}

export async function PATCH(req: NextRequest, { params }: { params: { id: string } }) {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
        return NextResponse.json({ message: 'Bạn cần đăng nhập để cập nhật người dùng.' }, { status: 401 });
    }
    try {
        const body = await req.json();
        const response = await fetch(`${getBackendUrl()}/admin/users/${encodeURIComponent(params.id)}`, {
            method: 'PATCH',
            headers: { 'Content-Type': 'application/json', 'Authorization': authHeader },
            body: JSON.stringify(body ?? {}),
        });
        const data = await response.json().catch(() => null);
        if (!response.ok) {
            return NextResponse.json({ message: (data as any)?.message || 'Không cập nhật được người dùng' }, { status: response.status });
        }
        return NextResponse.json(unwrapApiResponse(data));
    }
    catch (error) {
        console.error('API Route Error:', error);
        return NextResponse.json({ message: 'Lỗi kết nối tới dịch vụ admin' }, { status: 500 });
    }
}

export const dynamic = 'force-dynamic';
