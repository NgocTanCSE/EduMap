// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import * as React from "react";
import { cn } from "@/src/lib/utils";

const Avatar = React.forwardRef<HTMLDivElement, React.HTMLAttributes<HTMLDivElement>>(
    ({ className, ...props }, ref) => (
        <div
            ref={ref}
            className={cn("relative flex h-10 w-10 shrink-0 items-center justify-center overflow-hidden rounded-full", className)}
            {...props}
        />
    ),
);
Avatar.displayName = "Avatar";

const AvatarImage = React.forwardRef<HTMLImageElement, React.ImgHTMLAttributes<HTMLImageElement>>(
    ({ className, src, onError, ...props }, ref) => {
        const [failed, setFailed] = React.useState(false);
        React.useEffect(() => setFailed(false), [src]);
        if (!src || failed) return null;
        return (
            <img
                ref={ref}
                src={src}
                onError={(event) => {
                    setFailed(true);
                    onError?.(event);
                }}
                className={cn("aspect-square h-full w-full object-cover", className)}
                {...props}
            />
        );
    },
);
AvatarImage.displayName = "AvatarImage";

const AvatarFallback = React.forwardRef<HTMLDivElement, React.HTMLAttributes<HTMLDivElement>>(
    ({ className, ...props }, ref) => (
        <div
            ref={ref}
            className={cn("flex h-full w-full items-center justify-center rounded-full bg-muted text-sm font-semibold text-foreground/70", className)}
            {...props}
        />
    ),
);
AvatarFallback.displayName = "AvatarFallback";

export { Avatar, AvatarImage, AvatarFallback };
