// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { NextRequest, NextResponse } from "next/server";
import { getBackendUrl } from "@/src/lib/api-config";
import { unwrapApiResponse } from "@/src/lib/api-utils";

export async function GET(req: NextRequest) {
    const authHeader = req.headers.get("Authorization");
    const headers: Record<string, string> = { "Content-Type": "application/json" };
    if (authHeader)
        headers["Authorization"] = authHeader;
    const qs = req.nextUrl.searchParams.toString();
    const url = `${getBackendUrl()}/resource-exchange/matches${qs ? `?${qs}` : ""}`;
    try {
        const response = await fetch(url, { method: "GET", headers });
        if (!response.ok) {
            return NextResponse.json({ message: "Không thể lấy danh sách cặp ghép" }, { status: response.status });
        }
        const data = await response.json();
        return NextResponse.json(unwrapApiResponse(data));
    }
    catch (error) {
        console.error("API Route Error:", error);
        return NextResponse.json({ message: "Lỗi kết nối tới backend" }, { status: 500 });
    }
}

export async function POST(req: NextRequest) {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
        return NextResponse.json({ message: "Bạn cần đăng nhập để lưu cặp ghép." }, { status: 401 });
    }
    try {
        const body = await req.json();
        const response = await fetch(`${getBackendUrl()}/resource-exchange/matches`, {
            method: "POST",
            headers: { "Content-Type": "application/json", "Authorization": authHeader },
            body: JSON.stringify(body ?? {}),
        });
        const data = await response.json().catch(() => null);
        if (!response.ok) {
            return NextResponse.json({ message: (data as any)?.message || "Không lưu được cặp ghép" }, { status: response.status });
        }
        return NextResponse.json(unwrapApiResponse(data));
    }
    catch (error) {
        console.error("API Route Error:", error);
        return NextResponse.json({ message: "Lỗi kết nối tới backend" }, { status: 500 });
    }
}

export const dynamic = "force-dynamic";
