# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

import openpyxl
import os

os.makedirs('scratch', exist_ok=True)
wb = openpyxl.load_workbook('EduMap_Documentation.xlsx')
with open('scratch/sheets.txt', 'w', encoding='utf-8') as f:
    for name in wb.sheetnames:
        f.write(name + '\n')
print("Done writing sheet names!")
