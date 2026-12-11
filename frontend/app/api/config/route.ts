// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { NextRequest, NextResponse } from 'next/server';
import { getBackendUrl } from '@/src/lib/api-config';
export const dynamic = 'force-dynamic';
export const revalidate = 0;
export async function GET(req: NextRequest) {
    const googleClientId = (process.env.GOOGLE_CLIENT_ID || process.env.NEXT_PUBLIC_GOOGLE_CLIENT_ID || '').trim();
    let devLoginEnabled = false;
    try {
        const res = await fetch(`${getBackendUrl()}/config`, {
            cache: 'no-store',
            signal: AbortSignal.timeout(4000),
            headers: req.headers.get('Authorization')
                ? { Authorization: req.headers.get('Authorization') as string }
                : undefined,
        });
        if (res.ok) {
            const json = await res.json();
            const data = json?.data ?? json;
            devLoginEnabled = data?.devLoginEnabled === true;
        }
    }
    catch {
        devLoginEnabled = false;
    }
    return NextResponse.json({ config: { googleClientId, devLoginEnabled } }, { headers: { 'Cache-Control': 'no-store, max-age=0' } });
}
