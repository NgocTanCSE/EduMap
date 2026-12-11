// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { NextRequest, NextResponse } from 'next/server';
import { getBackendUrl } from '@/src/lib/api-config';
import { unwrapApiResponse } from '@/src/lib/api-utils';
export async function GET(req: NextRequest, { params }: {
    params: {
        id: string;
    };
}) {
    const { id } = params;
    try {
        const response = await fetch(`${getBackendUrl()}/library/resources/${id}`);
        if (!response.ok) {
            const errorText = await response.text();
            console.error('Backend error:', errorText);
            return NextResponse.json({ message: 'Không tìm thấy tài liệu' }, { status: response.status });
        }
        const data = await response.json();
        return NextResponse.json(unwrapApiResponse(data));
    }
    catch (error) {
        console.error('API Route Error:', error);
        return NextResponse.json({ message: 'Lỗi kết nối tới thư viện' }, { status: 500 });
    }
}

export async function DELETE(req: NextRequest, { params }: {
    params: {
        id: string;
    };
}) {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
        return NextResponse.json({ message: 'Bạn cần đăng nhập để xoá học liệu.' }, { status: 401 });
    }
    try {
        const response = await fetch(`${getBackendUrl()}/library/resources/${encodeURIComponent(params.id)}`, {
            method: 'DELETE',
            headers: { 'Content-Type': 'application/json', 'Authorization': authHeader },
        });
        const data = await response.json().catch(() => null);
        if (!response.ok) {
            return NextResponse.json({ message: (data as any)?.message || 'Không xoá được học liệu' }, { status: response.status });
        }
        return NextResponse.json(unwrapApiResponse(data));
    }
    catch (error) {
        console.error('API Route Error:', error);
        return NextResponse.json({ message: 'Lỗi kết nối tới thư viện' }, { status: 500 });
    }
}
export const dynamic = 'force-dynamic';
