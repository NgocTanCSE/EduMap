# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

﻿#!/bin/sh

echo "Running database migrations..."
npm run migration:run


echo "Starting application..."
npm run start:prod
