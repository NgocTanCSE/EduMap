// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

export const logger = {
    info: (message: string, context?: any) => {
        console.info(`[INFO] ${new Date().toISOString()}: ${message}`, context || '');
    },
    error: (message: string, error?: any) => {
        console.error(`[ERROR] ${new Date().toISOString()}: ${message}`, error || '');
    },
    action: (actionName: string, details?: any) => {
        console.log(`[ACTION] ${new Date().toISOString()}: ${actionName}`, details || '');
    }
};
