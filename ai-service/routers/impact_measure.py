# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.



from datetime import date as _date
from fastapi import APIRouter, HTTPException
from pydantic import BaseModel, Field
from typing import Optional, Dict, Any, Tuple, List
import asyncio
import logging
import time

from models.impact_measure_models import (
    ImpactMeasureRequest,
    ImpactMeasureResponse,
)

logger = logging.getLogger("impact_measure")

router = APIRouter(prefix="/api/ai/impact", tags=["19. AI Impact Measurement"])



_CACHE: Dict[str, Tuple[float, Dict[str, Any]]] = {}
_CACHE_TTL_SECONDS = 24 * 3600


def _cache_get(key: str):
    entry = _CACHE.get(key)
    if not entry:
        return None
    expiry, value = entry
    if time.time() > expiry:
        _CACHE.pop(key, None)
        return None
    return value


def _cache_set(key: str, value: Dict[str, Any]):
    _CACHE[key] = (time.time() + _CACHE_TTL_SECONDS, value)


def _default_bbox(lat: float, lng: float, radius_km: float) -> Tuple[float, float, float, float]:
    """Build a bounding box around a center point. ~111 km per degree."""
    d = radius_km / 111.0
    return (lat - d, lat + d, lng - d, lng + d)


def _empty_degraded_report(region: str, reason: str, bbox: List[float]) -> Dict[str, Any]:
    """A valid-but-degraded report returned only when the service is broken —
    not when data is merely sparse (sparse data is flagged with
    ``degraded=True`` inside the service with a real baseline)."""
    return {
        "region": region,
        "bbox": bbox,
        "population_estimate": 0,
        "before": {
            "period": "trước triển khai",
            "access_rate": None,
            "user_count": None,
            "facility_count": 0,
            "usage_count": 0,
            "synthetic_baseline": False,
            "has_baseline": False,
        },
        "after": {
            "period": "sau triển khai",
            "access_rate": None,
            "user_count": None,
            "facility_count": 0,
            "usage_count": 0,
            "synthetic_baseline": False,
            "has_baseline": False,
        },
        "diff": {
            "access_rate_delta": None,
            "user_count_delta": None,
            "usage_count_delta": None,
            "coverage_improvement_pct": None,
        },
        "people_in_radius": {"before": None, "after": None, "delta": None, "radius_km": 5.0},
        "trend": {"monthly": [], "growth_rate_pct": 0.0, "trend": "ổn định"},
        "impact_score": None,
        "confidence_interval": None,
        "causal_notes": [
            "Dịch vụ đo lường tác động đang gián đoạn — kết quả trống.",
            "Để khẳng định nguyên nhân, đề xuất nghiên cứu RCT.",
        ],
        "narrative": 
                     "Vui lòng thử lại sau hoặc liên hệ quản trị viên.",
        "degraded": True,
        "reason": reason,
        "metadata": {
            "method": "impact_measure_v1",
            "data_source": "none",
            "has_baseline": False,
            "degraded": True,
            "reason": reason,
            "last_updated": _date.today().isoformat(),
        },
    }




@router.post("/measure", response_model=ImpactMeasureResponse)
async def measure_impact(request_data: ImpactMeasureRequest):
    """POST /api/ai/impact/measure → before/after impact report.

    Body:
        ``{"lat": 10.9525, "lng": 106.8778, "radius_km": 15,
           "deployment_date": "2025-01-01", "region": "Biên Hòa, Đồng Nai"}``

    or a bounding box:
        ``{"min_lat": ..., "max_lat": ..., "min_lng": ..., "max_lng": ...,
           "deployment_date": "2025-01-01"}``

    Returns the full impact-measurement report (see
    ``ImpactMeasureResponse``). The whole computation runs off the event loop
    via ``asyncio.to_thread`` and is cached for 24 h.
    """

    if request_data.min_lat is not None and request_data.max_lat is not None \
       and request_data.min_lng is not None and request_data.max_lng is not None:
        mn_lat, mx_lat = min(request_data.min_lat, request_data.max_lat), max(request_data.min_lat, request_data.max_lat)
        mn_lng, mx_lng = min(request_data.min_lng, request_data.max_lng), max(request_data.min_lng, request_data.max_lng)
        bbox = [round(mn_lat, 5), round(mx_lat, 5), round(mn_lng, 5), round(mx_lng, 5)]
    elif request_data.lat is not None and request_data.lng is not None:
        mn_lat, mx_lat, mn_lng, mx_lng = _default_bbox(
            request_data.lat, request_data.lng, request_data.radius_km
        )
        bbox = [round(mn_lat, 5), round(mx_lat, 5), round(mn_lng, 5), round(mx_lng, 5)]
    else:
        bbox = [10.75, 11.20, 106.60, 107.20]

    cache_key = (
        f"impact:{bbox[0]}:{bbox[1]}:{bbox[2]}:{bbox[3]}:"
        f"{request_data.deployment_date or ''}:"
        f"{'-'.join(sorted(request_data.facility_types or []))}"
    )

    cached = _cache_get(cache_key)
    if cached is not None:
        cached = dict(cached)
        cached["metadata"] = {**cached.get("metadata", {}), "cached": True}
        logger.info("impact measure cache hit: %s", cache_key)
        return cached

    try:
        from services.impact_measure import impact_measure

        result = await asyncio.to_thread(impact_measure.measure, request_data)

        _cache_set(cache_key, result)
        return result
    except HTTPException:
        raise
    except Exception as e:
        logger.exception("Error in impact/measure: %s", e)
        return _empty_degraded_report(
            request_data.region or "Biên Hòa, Đồng Nai",
            f"Tính toán đo lường tác động thất bại: {e}",
            bbox,
        )


@router.get("/metrics", response_model=Dict[str, Any])
async def get_impact_metrics(
    lat: Optional[float] = None,
    lng: Optional[float] = None,
    radius_km: float = 15.0,
    min_lat: Optional[float] = None,
    max_lat: Optional[float] = None,
    min_lng: Optional[float] = None,
    max_lng: Optional[float] = None,
    deployment_date: Optional[str] = None,
    region: Optional[str] = None,
    facility_types: Optional[str] = None,
):
    """GET /api/ai/impact/metrics → lightweight impact metrics summary.

    Same bbox resolution as POST /measure but returns a compact metrics dict
    (population, before/after access rates, impact score, coverage improvement)
    without the full narrative/trend. Falls back to the same degraded report
    shape when the DB or computation is unavailable.
    """

    class _Req:
        pass
    req = _Req()
    req.lat = lat
    req.lng = lng
    req.radius_km = radius_km or 15.0
    req.min_lat = min_lat
    req.max_lat = max_lat
    req.min_lng = min_lng
    req.max_lng = max_lng
    req.deployment_date = deployment_date
    req.region = region or "Biên Hòa, Đồng Nai"
    req.facility_types = facility_types.split(",") if facility_types else None

    cache_key = (
        f"impact_metrics:{lat or ''}:{lng or ''}:{min_lat or ''}:{max_lat or ''}:"
        f"{min_lng or ''}:{max_lng or ''}:{radius_km}:"
        f"{deployment_date or ''}:{region or ''}:{facility_types or ''}"
    )
    cached = _cache_get(cache_key)
    if cached is not None:
        cached = dict(cached)
        cached["metadata"] = {**cached.get("metadata", {}), "cached": True}
        logger.info("impact metrics cache hit: %s", cache_key)
        return cached

    try:
        from services.impact_measure import impact_measure
        result = await asyncio.to_thread(impact_measure.measure, req)
        _cache_set(cache_key, result)
        return result
    except HTTPException:
        raise
    except Exception as e:
        logger.exception("Error in impact/metrics: %s", e)

        if min_lat is not None and max_lat is not None and min_lng is not None and max_lng is not None:
            mn_lat, mx_lat = min(min_lat, max_lat), max(min_lat, max_lat)
            mn_lng, mx_lng = min(min_lng, max_lng), max(min_lng, max_lng)
            bbox = [round(mn_lat, 5), round(mx_lat, 5), round(mn_lng, 5), round(mx_lng, 5)]
        elif lat is not None and lng is not None:
            mn_lat, mx_lat, mn_lng, mx_lng = _default_bbox(lat, lng, radius_km)
            bbox = [round(mn_lat, 5), round(mx_lat, 5), round(mn_lng, 5), round(mx_lng, 5)]
        else:
            bbox = [10.75, 11.20, 106.60, 107.20]
        return _empty_degraded_report(
            region or "Biên Hòa, Đồng Nai",
            f"Tính toán metrics thất bại: {e}",
            bbox,
        )
