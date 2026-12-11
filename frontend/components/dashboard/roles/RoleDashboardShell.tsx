"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import Link from "next/link";
import {
    Award,
    ArrowRight,
    BookOpen,
    Calendar,
    Heart,
    Loader2,
    MapPin,
    ShieldCheck,
    Sparkles,
    Users,
    type LucideIcon,
} from "lucide-react";
import type {
    RoleDashboardConfig,
    RoleDashboardData,
    RoleStatIcon,
    RoleDashboardUser,
} from "@/src/lib/role-dashboard";
import { useCountUp } from "@/src/lib/useMotion";

const STAT_ICONS: Record<RoleStatIcon, LucideIcon> = {
    book: BookOpen,
    users: Users,
    award: Award,
    shield: ShieldCheck,
    calendar: Calendar,
    map: MapPin,
    sparkles: Sparkles,
    heart: Heart,
};

function StatValue({ value }: { value: number }) {
    const animated = useCountUp(value);
    return (
        <p className="animate-count-glow mt-3 font-mono text-2xl font-black tracking-tight text-foreground sm:text-3xl">
            {animated.toLocaleString("vi-VN")}
        </p>
    );
}

const GREETING_BY_HOUR = (hour: number): string => {
    if (hour < 11) return "Chào buổi sáng";
    if (hour < 14) return "Chào buổi trưa";
    if (hour < 18) return "Chào buổi chiều";
    return "Chào buổi tối";
};

const formatLongDate = (): string =>
    new Intl.DateTimeFormat("vi-VN", {
        weekday: "long",
        day: "numeric",
        month: "long",
        year: "numeric",
    }).format(new Date());

const PANEL_ICONS: RoleStatIcon[] = ["book", "users", "heart", "shield"];

export type RoleDashboardShellProps = {
    config: RoleDashboardConfig;
    user: RoleDashboardUser | null;
    variant?: "page" | "drawer";
    stats: Record<string, number>;
    panels: Record<string, RoleDashboardData["panels"][string]>;
    loading?: boolean;
    error?: string;
};

export function RoleDashboardShell({
    config,
    user,
    variant = "page",
    stats,
    panels,
    loading = false,
    error,
}: RoleDashboardShellProps) {
    const isDrawer = variant === "drawer";
    const greeting = GREETING_BY_HOUR(new Date().getHours());
    const displayName = user?.fullName?.trim() || user?.email || "bạn";

    return (
        <div className={isDrawer ? "space-y-4" : "space-y-6"}>
            <section
                className={`relative overflow-hidden rounded-[22px] border border-border bg-card shadow-orvel ${
                    isDrawer ? "p-5" : "p-6 sm:p-8"
                }`}
            >
                <div aria-hidden="true" className="animate-aura-pulse pointer-events-none absolute -right-24 -top-24 h-64 w-64 rounded-full bg-foreground/10 blur-3xl" />
                <div className="flex items-center gap-2 text-[11px] font-semibold uppercase tracking-wider text-muted-foreground">
                    <span className="inline-block h-1.5 w-1.5 rounded-full bg-primary" />
                    <span>{formatLongDate()}</span>
                </div>

                <h1
                    className={`mt-2 font-extrabold tracking-tight text-foreground ${
                        isDrawer ? "text-xl" : "text-2xl sm:text-3xl"
                    }`}
                >
                    {config.title}
                </h1>

                <p className="mt-1.5 max-w-2xl text-sm leading-relaxed text-muted-foreground">
                    {config.subtitle}
                </p>

                <p className="mt-3 text-xs text-muted-foreground/70">
                    {greeting}, {displayName}.
                </p>

                <div className="mt-5 flex flex-wrap items-center gap-2.5">
                    <Link
                        href={config.primaryCta.href}
                        className="inline-flex h-10 items-center gap-2 rounded-xl bg-primary px-4 text-xs font-semibold text-primary-foreground shadow-sm transition-all hover:bg-primary/90 active:scale-[0.98]"
                    >
                        {config.primaryCta.label}
                        <ArrowRight className="h-3.5 w-3.5" />
                    </Link>
                    {config.secondaryCta ? (
                        <Link
                            href={config.secondaryCta.href}
                            className="inline-flex h-10 items-center gap-2 rounded-xl border border-border bg-card px-4 text-xs font-semibold text-foreground shadow-sm transition-colors hover:bg-muted"
                        >
                            {config.secondaryCta.label}
                        </Link>
                    ) : null}
                    {loading ? (
                        <span className="inline-flex items-center gap-1.5 text-[11px] font-medium text-muted-foreground">
                            <Loader2 className="h-3.5 w-3.5 animate-spin" />
                            Đang tải số liệu
                        </span>
                    ) : null}
                </div>

                {error ? (
                    <p className="mt-3 rounded-xl border border-border/70 bg-secondary/40 px-3 py-2 text-[11px] text-muted-foreground">
                        {error}
                    </p>
                ) : null}
            </section>

            <section className="grid grid-cols-2 gap-4 lg:grid-cols-4">
                {config.stats.map((stat, statIndex) => {
                    const Icon = STAT_ICONS[stat.icon];
                    const value = stats[stat.key] ?? 0;
                    return (
                        <div
                            key={stat.key}
                            style={{ animationDelay: `${statIndex * 90}ms` }}
                            className="animate-stat-rise rounded-[22px] border border-border bg-card p-4 shadow-orvel transition-shadow duration-300 hover:shadow-xl sm:p-5"
                        >
                            <div className="flex h-8 w-8 items-center justify-center rounded-lg bg-secondary">
                                <Icon className="h-4 w-4 text-foreground/70" />
                            </div>
                            <StatValue value={value} />
                            <p className="mt-1 text-[11px] font-bold uppercase tracking-wider text-muted-foreground">
                                {stat.label}
                            </p>
                            <p className="line-clamp-2 text-[10px] leading-snug text-muted-foreground/70">
                                {stat.subtext}
                            </p>
                        </div>
                    );
                })}
            </section>

            {config.quickActions && config.quickActions.length > 0 ? (
                <section aria-label="Hành động nhanh" className="rounded-[22px] border border-border bg-card p-4 shadow-orvel sm:p-5">
                    <p className="mb-3 text-[11px] font-bold uppercase tracking-wider text-muted-foreground">Hành động nhanh</p>
                    <div className={`grid gap-2.5 ${isDrawer ? "grid-cols-1" : "sm:grid-cols-3"}`}>
                        {config.quickActions.map((action) => {
                            const ActionIcon = STAT_ICONS[action.icon];
                            return (
                                <Link
                                    key={action.href + action.label}
                                    href={action.href}
                                    className="group inline-flex min-h-[44px] items-center gap-2.5 rounded-xl border border-border bg-secondary/50 px-3.5 py-2.5 text-sm font-semibold text-foreground transition-colors hover:border-primary/40 hover:bg-primary/10 hover:text-primary"
                                >
                                    <ActionIcon className="h-4 w-4 shrink-0 text-foreground/70 transition-colors group-hover:text-primary" />
                                    <span className="truncate">{action.label}</span>
                                    <ArrowRight className="ml-auto h-3.5 w-3.5 shrink-0 text-muted-foreground transition-transform group-hover:translate-x-0.5 group-hover:text-primary" />
                                </Link>
                            );
                        })}
                    </div>
                </section>
            ) : null}

            <section className={`grid gap-6 ${isDrawer ? "grid-cols-1" : "lg:grid-cols-2"}`}>
                {config.panels.map((panel, index) => {
                    const items = panels[panel.id] ?? [];
                    const PanelIcon = STAT_ICONS[PANEL_ICONS[index % PANEL_ICONS.length]];

                    return (
                        <div
                            key={panel.id}
                            style={{ animationDelay: `${(index + config.stats.length) * 80}ms` }}
                            className="animate-card-pop min-w-0 rounded-[22px] border border-border bg-card p-5 shadow-orvel transition-shadow duration-300 hover:shadow-lg sm:p-6"
                        >
                            <div className="flex flex-wrap items-start justify-between gap-x-3 gap-y-1.5">
                                <div className="flex min-w-0 flex-1 items-center gap-3">
                                    <div className="flex h-8 w-8 shrink-0 items-center justify-center rounded-xl bg-secondary text-foreground/70">
                                        <PanelIcon className="h-4 w-4" />
                                    </div>
                                    <div className="min-w-0">
                                        <h2 className="truncate text-base font-bold text-foreground">
                                            {panel.title}
                                        </h2>
                                        <p className="line-clamp-2 text-xs text-muted-foreground">
                                            {panel.subtitle}
                                        </p>
                                    </div>
                                </div>
                                <Link
                                    href={panel.href}
                                    className="shrink-0 self-start text-xs font-semibold text-primary hover:underline"
                                >
                                    {panel.hrefLabel}
                                </Link>
                            </div>

                            {items.length === 0 ? (
                                <div className="mt-4 rounded-xl border border-dashed border-border/80 bg-secondary/20 p-6 text-center">
                                    <PanelIcon className="mx-auto h-8 w-8 text-muted-foreground/40" />
                                    <p className="mt-2.5 text-xs text-muted-foreground">
                                        {panel.emptyText}
                                    </p>
                                    <Link
                                        href={panel.href}
                                        className="mt-3 inline-flex items-center gap-1 text-xs font-semibold text-primary hover:underline"
                                    >
                                        {panel.hrefLabel}
                                        <ArrowRight className="h-3 w-3" />
                                    </Link>
                                </div>
                            ) : (
                                <ul className="mt-4 space-y-2.5">
                                    {items.map((item) => (
                                        <li
                                            key={item.id}
                                            className="rounded-xl border border-border/70 bg-secondary/40 p-3.5 transition-colors hover:bg-secondary/70"
                                        >
                                            <p className="line-clamp-2 break-words text-sm font-semibold text-foreground">
                                                {item.title}
                                            </p>
                                            {item.sub ? (
                                                <p className="mt-0.5 line-clamp-2 break-words text-[11px] text-muted-foreground">
                                                    {item.sub}
                                                </p>
                                            ) : null}
                                        </li>
                                    ))}
                                </ul>
                            )}
                        </div>
                    );
                })}
            </section>
        </div>
    );
}
