'use client';
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import React, { useEffect, useState } from 'react';
import { usePathname } from 'next/navigation';
import { QuickDock } from '@/components/ui/magic/QuickDock';
import { BottomNav } from '@/components/ui/BottomNav';
import { DashboardDrawer } from '@/components/dashboard/DashboardDrawer';
import { ErrorBoundary } from '@/components/ui/ErrorBoundary';
const FULL_SCREEN_PREFIXES = ['/auth', '/admin', '/mentor/call'];
export default function AppLayout({ children }: {
    children: React.ReactNode;
}) {
    const pathname = usePathname() || '';
    const isFullScreen = FULL_SCREEN_PREFIXES.some((p) => pathname.startsWith(p));
    const [dashboardOpen, setDashboardOpen] = useState(false);
    useEffect(() => {
        setDashboardOpen(false);
    }, [pathname]);
    if (isFullScreen) {
        return <>{children}</>;
    }
    return (<div className="flex flex-1 flex-col bg-background">
      <div id="app-content" className={`flex-1 ${pathname.startsWith('/map') ? '' : 'pb-28 md:pb-24'}`}>
        <ErrorBoundary key={pathname}>{children}</ErrorBoundary>
      </div>
      <BottomNav/>
      <QuickDock onOpenDashboard={() => setDashboardOpen(true)}/>
      <DashboardDrawer open={dashboardOpen} onClose={() => setDashboardOpen(false)}/>
    </div>);
}
