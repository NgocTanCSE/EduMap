// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import * as React from "react";
import { cn } from "@/src/lib/utils";
export type BadgeVariant = "default" | "secondary" | "destructive" | "outline";
export interface BadgeProps extends React.HTMLAttributes<HTMLDivElement> {
    children?: React.ReactNode;
    variant?: BadgeVariant;
}
export function Badge({ className, variant = "default", ...props }: BadgeProps) {
    const base = "inline-flex items-center rounded-full px-2.5 py-0.5 text-xs font-medium transition-colors";
    const variantClass = variant === "secondary"
        ? "bg-secondary text-secondary-foreground"
        : variant === "destructive"
            ? "bg-destructive text-destructive-foreground"
            : variant === "outline"
                ? "border border-input bg-background text-foreground"
                : "bg-primary text-primary-foreground";
    return <div className={cn(base, variantClass, className)} {...props}/>;
}
