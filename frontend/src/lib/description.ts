// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

const PROVENANCE_RE = /\s*Nguồn chính thức:\s*(\S+)\s*·\s*Kiểm chứng:\s*([^\n]+)/i;

export function descriptionBody(raw?: string | null): string {
    if (!raw)
        return "";
    return raw.replace(/\s*Nguồn chính thức:[\s\S]*$/i, "").trim();
}

export function descriptionSource(raw?: string | null, fallback?: string | null): string | undefined {
    const fromRaw = raw?.match(PROVENANCE_RE)?.[1];
    const url = fromRaw || fallback || "";
    return /^https?:\/\//i.test(url) ? url : undefined;
}

export function descriptionVerifiedAt(raw?: string | null): string | undefined {
    const value = raw?.match(PROVENANCE_RE)?.[2]?.trim();
    return value || undefined;
}

export function daysUntilLabel(startDate?: string | null): string | undefined {
    if (!startDate)
        return undefined;
    const start = new Date(startDate);
    if (Number.isNaN(start.getTime()))
        return undefined;
    const today = new Date();
    today.setHours(0, 0, 0, 0);
    start.setHours(0, 0, 0, 0);
    const days = Math.round((start.getTime() - today.getTime()) / 86_400_000);
    if (days < 0)
        return "Đã diễn ra";
    if (days === 0)
        return "Diễn ra hôm nay";
    if (days === 1)
        return "Diễn ra ngày mai";
    return `Còn ${days} ngày`;
}
