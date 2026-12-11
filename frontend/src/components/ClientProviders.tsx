"use client";
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import React, { useEffect } from 'react';
import { socketService } from "@/src/services/socket.service";
import { installMockApi } from '@/src/mock/install';

installMockApi();
export default function ClientProviders({ children }: {
    children: React.ReactNode;
}) {
    useEffect(() => {
        socketService.connect();
        return () => socketService.disconnect();
    }, []);
    return <>{children}</>;
}
