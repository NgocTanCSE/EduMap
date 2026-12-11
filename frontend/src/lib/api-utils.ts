// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

export function unwrapApiResponse<T = unknown>(json: unknown): T {
    const obj = json as any;
    return obj?.data ?? obj;
}
