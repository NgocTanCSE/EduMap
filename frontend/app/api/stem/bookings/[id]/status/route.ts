// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { NextRequest, NextResponse } from 'next/server';
import { getBackendUrl } from '@/src/lib/api-config';
import { unwrapApiResponse } from '@/src/lib/api-utils';
export async function PATCH(req: NextRequest, { params }: {
    params: {
        id: string;
    };
}) {
    const { id } = params;
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
        return NextResponse.json({ message: 'Vui lòng đăng nhập để cập nhật lịch đặt' }, { status: 401 });
    }
    const body = await req.json().catch(() => ({}));
    try {
        const response = await fetch(`${getBackendUrl()}/stem/bookings/${id}/status`, {
            method: 'PATCH',
            headers: {
                'Content-Type': 'application/json',
                'Authorization': authHeader,
            },
            body: JSON.stringify(body),
        });
        const data = await response.json().catch(() => ({}));
        return NextResponse.json(unwrapApiResponse(data), { status: response.status });
    }
    catch (error) {
        console.error('API Route Error:', error);
        return NextResponse.json({ message: 'Lỗi kết nối tới dịch vụ STEM' }, { status: 500 });
    }
}
export const dynamic = 'force-dynamic';
