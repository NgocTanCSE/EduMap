# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

import os

path = r"c:\Users\Ngoc Tan\Downloads\EduMap\frontend\app\marketplace\cart\page.tsx"
with open(path, "r", encoding="utf-8") as f:
    c = f.read()

if "GraduationCap" not in c.split("from 'lucide-react'")[0]:
    c = c.replace("ShoppingCart,", "ShoppingCart, GraduationCap,")

with open(path, "w", encoding="utf-8") as f:
    f.write(c)
