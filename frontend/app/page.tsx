// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { redirect } from 'next/navigation';
export default function HomePage() {
    redirect('/auth/login');
}
