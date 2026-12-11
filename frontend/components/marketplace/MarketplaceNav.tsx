'use client';
// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { GraduationCap, ShoppingBag, ShoppingCart, Store } from 'lucide-react';
import { cn } from '@/src/lib/utils';
const TABS = [
    { href: '/map?tool=market', label: 'Chia sẻ & trao đổi', icon: Store },
    { href: '/marketplace/products', label: 'Văn phòng phẩm', icon: ShoppingBag },
    { href: '/marketplace/services', label: 'Khóa học & dịch vụ', icon: GraduationCap },
    { href: '/marketplace/cart', label: 'Giỏ hàng', icon: ShoppingCart },
] as const;
export function MarketplaceNav({ cartCount = 0 }: {
    cartCount?: number;
}) {
    const pathname = usePathname() || '/marketplace';
    return (<nav aria-label="Khu chợ EduMap" className="inline-flex gap-1.5 overflow-x-auto rounded-2xl border border-border/80 bg-muted/60 p-1.5 shadow-xs">
      {TABS.map(({ href, label, icon: Icon }) => {
            const active = href === '/map?tool=market' ? false : pathname.startsWith(href);
            return (<Link key={href} href={href} aria-current={active ? 'page' : undefined} className={cn('inline-flex shrink-0 items-center gap-2 rounded-lg px-3 py-2 text-xs font-semibold transition-colors', active
                    ? 'bg-primary/10 text-primary'
                    : 'text-muted-foreground hover:bg-muted/60 hover:text-foreground')}>
            <Icon className="h-4 w-4"/>
            {label}
            {href === '/marketplace/cart' && cartCount > 0 && (<span className="rounded-full bg-primary px-1.5 py-0.5 text-[10px] font-bold leading-none text-primary-foreground">
                {cartCount}
              </span>)}
          </Link>);
        })}
    </nav>);
}
