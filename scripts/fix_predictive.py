# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

import os

path = r"c:\Users\Ngoc Tan\Downloads\EduMap\frontend\app\career\predictive\page.tsx"
with open(path, "r", encoding="utf-8") as f:
    lines = f.readlines()

new_lines = []
for i, line in enumerate(lines):
    new_lines.append(line)
    if line.strip() == "}":
        if i >= 190 and "export default" not in "".join(lines[i:]):
            break

with open(path, "w", encoding="utf-8") as f:
    f.writelines(new_lines)
