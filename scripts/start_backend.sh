#!/bin/bash

# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

echo "=== Backend Pre-flight Check ==="


echo -n "Testing PostgreSQL connection... "
if PGPASSWORD="${DB_PASSWORD:-password123}" psql -h localhost -U "${DB_USERNAME:-admin}" -d "${DB_DATABASE:-edumap_db}" -c "SELECT 1;" > /dev/null 2>&1; then
    echo "OK ✅"
else
    echo "FAILED ❌"
    echo "PostgreSQL is not reachable. Retrying in 5 seconds..."
    sleep 5
fi


echo -n "Testing Redis connection... "
if redis-cli -h localhost ping 2>/dev/null | grep -q PONG; then
    echo "OK ✅"
else
    echo "FAILED ❌"
    echo "Redis is not reachable. Retrying in 5 seconds..."
    sleep 5
fi

echo "=== Starting NestJS Backend ==="
cd /app/backend
exec node dist/main
