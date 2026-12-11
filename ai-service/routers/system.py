# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""AI service system status router — /api/ai/system/status

Provides RAM monitoring and provider chain status for OOM guard +
observability. No local models are loaded anymore — AI answers come from
remote APIs or template fallbacks.
"""

import subprocess
import json
import os
import time

from fastapi import APIRouter
from typing import Dict, Any

from services.llm_service import llm_service
from services.vector_store import vector_store
from utils.memory_guard import _get_ram_info, check_oom, OOM_STATUS, RAM_THRESHOLD_GB

router = APIRouter(tags=["system"])

# Reachability results: URL -> (status_code, monotonic timestamp).
_reachable_cache: Dict[str, tuple] = {}
_REACHABLE_CACHE_TTL = 60.0


def _endpoint_reachable(url, timeout: float = 4.0) -> int:
    """Return the HTTP status code (or 0) of a GET, via curl --ipv4.

    Mirrors the provider chain (curl --ipv4 --insecure), so the value reported
    here is what the real AI flows actually experience on this host.

    Result is cached for ``CACHE_TTL`` seconds so a status request never adds
    a full network round-trip (unreachable hosts time out, which is slow).
    """
    import time as _time

    cache_key = url
    cached = _reachable_cache.get(cache_key)
    if cached is not None and _time.monotonic() - cached[1] < _REACHABLE_CACHE_TTL:
        return cached[0]
    try:
        proc = subprocess.run(
            ["curl", "--ipv4", "--insecure", "-sS", "-m", str(int(timeout)), "-o", "/dev/null", "-w", "%{http_code}", url],
            capture_output=True, text=True, timeout=timeout + 2,
        )
        code = (proc.stdout or "0").strip()
        result = int(code) if code and code.isdigit() else 0
    except Exception:
        result = 0
    _reachable_cache[cache_key] = (result, _time.monotonic())
    return result


@router.get("/api/ai/system/status")
async def system_status() -> Dict[str, Any]:
    """Full system status: RAM, loaded models, provider chain, OOM guard."""
    ram = _get_ram_info()


    models = {
        "embedding_model": {
            "note": "Embeddings come from the configured provider — no local model"
        },
        "reranker_model": {
            "note": "Reranking no longer used — ChromaDB returns results unchanged"
        },
    }



    providers = {
        "chat": {
            "configured": bool(getattr(llm_service, "has_chat", False)),
            "model": getattr(llm_service, "chat_model_name", None),
            "reachable": _endpoint_reachable("https://generativelanguage.googleapis.com/"),
            "note": "Text generation (Gemini — set GEMINI_API_KEYS as host secret)",
        },
        "embedding": {
            "configured": bool(getattr(vector_store, "has_embedding", False)),
            "model": os.getenv("GEMINI_EMBED_MODEL", "gemini-embedding-001"),
            "reachable": _endpoint_reachable("https://generativelanguage.googleapis.com/"),
            "note": "Embeddings (Gemini — set GEMINI_API_KEYS as host secret)",
        },
        # Gemini probe: GET ListModels with a DUMMY key (no real key needed).
        #  400 = endpoint reachable (Google replies "API key not valid" JSON)
        #  403 = Google frontend rejects this source IP (datacenter block, known
        #        Render issue — see discuss.ai.google.dev thread 172705)
        #  0   = network/TLS blackhole (timeout / connection refused)
        "gemini_probe": {
            "reachable": _endpoint_reachable(
                "https://generativelanguage.googleapis.com/v1beta/models"
                "?key=AIzaSyProbeDummyKey0000000000000000000000"
            ),
            "note": "400=OK(đổi Gemini được) 403=Google chặn IP datacenter 0=TLS/network chết",
        },
    }



    oom_risk = "LOW" if ram["available_gb"] > RAM_THRESHOLD_GB else "HIGH"

    return {
        "ram": ram,
        "ram_threshold_gb": RAM_THRESHOLD_GB,
        "oom_risk": oom_risk,
        "oom_guard": {
            "enabled": OOM_STATUS["enabled"],
            "checks_count": OOM_STATUS["checks_count"],
            "last_triggered": OOM_STATUS["last_triggered"],
        },
        "models": models,
        "providers": providers,
        "status": "healthy" if ram["available_gb"] > 2.0 else "critical",
    }


@router.get("/api/ai/system/health")
async def system_health() -> Dict[str, Any]:
    """Lightweight health check — minimal overhead for load balancers."""
    ram = _get_ram_info()
    return {
        "status": "ok" if ram["available_gb"] > 2.0 else "critical",
        "ram_available_gb": round(ram["available_gb"], 2),
        "ram_total_gb": round(ram["total_gb"], 2),
    }


__all__ = ["router", "system_status", "system_health"]
