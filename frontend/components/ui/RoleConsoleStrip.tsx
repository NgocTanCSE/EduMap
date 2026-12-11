"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import Link from "next/link";
import type { LucideIcon } from "lucide-react";

export type RoleTone = "primary" | "info" | "success";

const TONE_CLASS: Record<RoleTone, { strip: string; chip: string; icon: string }> = {
    primary: {
        strip: "border-primary/30 bg-primary/10",
        chip: "border-primary/30 bg-primary/15 text-primary",
        icon: "bg-primary/15 text-primary",
    },
    info: {
        strip: "border-info/30 bg-info/10",
        chip: "border-info/30 bg-info/15 text-info",
        icon: "bg-info/15 text-info",
    },
    success: {
        strip: "border-success/30 bg-success/10",
        chip: "border-success/30 bg-success/15 text-success",
        icon: "bg-success/15 text-success",
    },
};

export type RoleConsoleChip = {
    label: string;
    value: string;
};

export function RoleConsoleStrip({
    icon: Icon,
    tone,
    roleLabel,
    summary,
    chips,
    actions,
}: {
    icon: LucideIcon;
    tone: RoleTone;
    roleLabel: string;
    summary: string;
    chips: RoleConsoleChip[];
    actions?: React.ReactNode;
}) {
    const t = TONE_CLASS[tone];
    return (
        <section className={`flex flex-col gap-4 rounded-[22px] border p-5 sm:flex-row sm:items-center sm:justify-between ${t.strip}`}>
            <div className="flex min-w-0 items-start gap-3.5">
                <span className={`flex h-11 w-11 shrink-0 items-center justify-center rounded-xl ${t.icon}`}>
                    <Icon className="h-5 w-5" />
                </span>
                <div className="min-w-0">
                    <span className={`inline-flex items-center rounded-full border px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider ${t.chip}`}>
                        {roleLabel}
                    </span>
                    <p className="mt-1.5 text-sm font-semibold text-foreground">{summary}</p>
                    {chips.length > 0 ? (
                        <div className="mt-2 flex flex-wrap gap-x-4 gap-y-1">
                            {chips.map((chip) => (
                                <span key={chip.label} className="text-[11px] text-foreground/60">
                                    <span className="font-bold text-foreground">{chip.value}</span> {chip.label}
                                </span>
                            ))}
                        </div>
                    ) : null}
                </div>
            </div>
            {actions ? <div className="flex shrink-0 flex-wrap items-center gap-2">{actions}</div> : null}
        </section>
    );
}

export default RoleConsoleStrip;
