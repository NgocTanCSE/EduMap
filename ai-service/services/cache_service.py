# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

import os
try:
    import redis
except ImportError:
    redis = None
import json
from functools import wraps

class CacheService:
    def __init__(self):
        self.enabled = False
        self.redis_client = None
        if redis is None:
            print("Redis module not available. Caching disabled.")
            return
        self.enabled = os.getenv("CACHE_ENABLED", "true").lower() == "true"
        self.redis_host = os.getenv("REDIS_HOST", "")
        self.redis_url = os.getenv("REDIS_URL", "")
        self.redis_port = int(os.getenv("REDIS_PORT", 6379))

        # Prod (Render) has no Redis: probing DNS for "redis"/"localhost" would
        # block import for many seconds and delay the health-check response.
        # Only connect when a host/url is explicitly configured.
        if self.enabled and not (self.redis_host or self.redis_url):
            self.enabled = False
            return

        if self.enabled:
            candidates = [self.redis_host] if self.redis_host else []
            candidates += [h for h in ("redis", "localhost", "127.0.0.1") if h not in candidates]
            connected = False
            for host in candidates:
                try:
                    self.redis_client = redis.Redis(
                        host=host,
                        port=self.redis_port,
                        db=0,
                        decode_responses=True,
                        socket_timeout=1,
                        socket_connect_timeout=1,
                    )
                    self.redis_client.ping()
                    self.redis_host = host
                    print(f"Connected to Redis at {host}:{self.redis_port}")
                    connected = True
                    break
                except Exception:
                    continue

            if not connected:
                print("Redis connection failed on all common hosts. Caching disabled.")
                self.enabled = False

    def get(self, key):
        if not self.enabled or not self.redis_client:
            return None
        try:
            data = self.redis_client.get(key)
            return json.loads(data) if data else None
        except:
            return None

    def set(self, key, value, ttl=3600):
        if not self.enabled or not self.redis_client:
            return
        try:
            self.redis_client.setex(key, ttl, json.dumps(value))
        except:
            pass

cache_service = CacheService()
