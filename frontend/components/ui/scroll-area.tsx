// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import * as React from "react";
import { cn } from "@/src/lib/utils";
const ScrollArea = React.forwardRef<HTMLDivElement, React.HTMLAttributes<HTMLDivElement>>(({ className, children, ...props }, ref) => (<div ref={ref} className={cn("relative overflow-auto", className)} {...props}>
    {children}
  </div>));
ScrollArea.displayName = "ScrollArea";
export { ScrollArea };
