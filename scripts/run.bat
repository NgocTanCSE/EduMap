@echo off
REM SPDX-License-Identifier: Apache-2.0
REM Copyright 2026 NgocTanCSE and contributors
REM
REM Licensed under the Apache License, Version 2.0; see LICENSE.

python -m venv .venv
call .venv\Scripts\activate.bat
pip install pandas openpyxl >nul 2>&1
python read_excel.py