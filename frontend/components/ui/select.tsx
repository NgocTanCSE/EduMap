// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import * as React from "react";
import { cn } from "@/src/lib/utils";
export interface SelectProps extends React.SelectHTMLAttributes<HTMLSelectElement> {
}
const Select = React.forwardRef<HTMLSelectElement, SelectProps>(({ className, ...props }, ref) => {
    return (<select className={cn("form-select", className)} ref={ref} {...props}/>);
});
Select.displayName = "Select";
export { Select };
