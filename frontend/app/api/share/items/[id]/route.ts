// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { NextRequest, NextResponse } from 'next/server';
import { getBackendUrl } from '@/src/lib/api-config';
import { unwrapApiResponse } from '@/src/lib/api-utils';
export async function GET(req: NextRequest) {
    try {
        const url = new URL(req.url);
        const id = url.pathname.split('/').slice(-2, -1)[0];
        const authHeader = req.headers.get('Authorization');
        const headers: Record<string, string> = { 'Content-Type': 'application/json' };
        if (authHeader)
            headers['Authorization'] = authHeader;
        const response = await fetch(`${getBackendUrl()}/share/items/${id}`, { headers });
        const data = await response.json();
        return NextResponse.json(unwrapApiResponse(data), { status: response.status });
    }
    catch (error) {
        console.error('API Route Error:', error);
        return NextResponse.json({ message: 'Lỗi kết nối' }, { status: 500 });
    }
}
export async function PUT(req: NextRequest) {
    try {
        const body = await req.json();
        const url = new URL(req.url);
        const id = url.pathname.split('/').slice(-2, -1)[0];
        const authHeader = req.headers.get('Authorization');
        const headers: Record<string, string> = { 'Content-Type': 'application/json' };
        if (authHeader)
            headers['Authorization'] = authHeader;
        const response = await fetch(`${getBackendUrl()}/share/items/${id}`, {
            method: 'PUT',
            headers,
            body: JSON.stringify(body),
        });
        const data = await response.json();
        return NextResponse.json(unwrapApiResponse(data), { status: response.status });
    }
    catch (error) {
        console.error('API Route Error:', error);
        return NextResponse.json({ message: 'Lỗi kết nối' }, { status: 500 });
    }
}
export async function DELETE(req: NextRequest) {
    try {
        const url = new URL(req.url);
        const id = url.pathname.split('/').slice(-2, -1)[0];
        const authHeader = req.headers.get('Authorization');
        const headers: Record<string, string> = { 'Content-Type': 'application/json' };
        if (authHeader)
            headers['Authorization'] = authHeader;
        const response = await fetch(`${getBackendUrl()}/share/items/${id}`, {
            method: 'DELETE',
            headers,
        });
        const data = await response.json();
        return NextResponse.json(unwrapApiResponse(data), { status: response.status });
    }
    catch (error) {
        console.error('API Route Error:', error);
        return NextResponse.json({ message: 'Lỗi kết nối' }, { status: 500 });
    }
}
