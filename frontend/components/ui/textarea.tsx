// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import * as React from "react";
import { cn } from "@/src/lib/utils";
export interface TextareaProps extends React.TextareaHTMLAttributes<HTMLTextAreaElement> {
}
const Textarea = React.forwardRef<HTMLTextAreaElement, TextareaProps>(({ className, ...props }, ref) => {
    return (<textarea className={cn("form-textarea", className)} ref={ref} {...props}/>);
});
Textarea.displayName = "Textarea";
export { Textarea };
