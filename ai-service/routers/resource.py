# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.



from fastapi import APIRouter, HTTPException
from pydantic import BaseModel, Field
from typing import List, Optional, Dict, Any

router = APIRouter(prefix="/api/ai/resource", tags=["13. AI Resource Optimizer"])



from services import response_cache

_solver = None
_solver_loaded = False


def _get_solver():
    """Return the ResourceOptimizer singleton, importing it lazily."""
    global _solver, _solver_loaded
    if not _solver_loaded:
        try:
            from services.resource_optimizer import resource_optimizer
            _solver = resource_optimizer
        except Exception as e:
            print(f"[resource] Solver import failed: {e}")
        _solver_loaded = True
    return _solver


class ResourceOptimizeRequest(BaseModel):
    """Request body for the MCLP resource optimisation.

    ``demand_points`` must be real POIs (the map backend sends them). When it
    is empty the endpoint answers ``status: degraded`` with an empty
    FeatureCollection — it never invents learners around ``center``.
    ``candidate_locations`` may be omitted, in which case a grid of candidate
    sites inside the region is proposed (those are proposals, not data).
    """
    budget: float = Field(default=30_000_000, description="Tổng ngân sách (VND)")
    coverage_radius_km: Optional[float] = Field(default=None, description="Bán kính phủ sóng (km) — ghi đè mặc định của từng loại hình")
    facility_types: Optional[Dict[str, Dict[str, Any]]] = Field(
        default=None,
        description="Cấu hình chi phí + bán kính cho từng loại cơ sở: {wifi:{cost,radius_km,label}, ...}"
    )
    demand_points: Optional[List[Dict[str, Any]]] = Field(
        default=None,
        description="Danh sách điểm nhu cầu (lat,lng,weight?) — vị trí người học"
    )
    candidate_locations: Optional[List[Dict[str, Any]]] = Field(
        default=None,
        description="Danh sách điểm ứng cử viên đặt cơ sở (lat,lng,facility_type?,name?)"
    )
    center: Optional[Dict[str, float]] = Field(
        default=None, description="Tâm vùng cho sinh dữ liệu mặc định {lat,lng}"
    )
    region_radius_km: Optional[float] = Field(
        default=10.0, description="Bán kính vùng (km) cho lưới/điểm mặc định"
    )


@router.post("/optimize")
async def optimize_resources(data: ResourceOptimizeRequest):
    """POST /api/ai/resource/optimize

    Runs the MCLP (Maximum Coverage Location Problem) solver to find the
    optimal placement of educational facilities (Wi-Fi, computers, libraries,
    study spaces) within a budget.

    Returns a GeoJSON ``FeatureCollection`` where each ``Feature`` is a
    selected facility tagged with its plan (A/B/C), the unserved learners as
    ``gap`` features, plus ``plans`` and ``summary`` metadata.
    """
    solver = _get_solver()
    if solver is None:
        raise HTTPException(
            status_code=503,
            detail="Resource Optimizer (scipy) chưa sẵn sàng. "
                   "scipy.optimize.milp là bắt buộc."
        )

    try:

        request_data = data.model_dump(exclude_unset=True) if hasattr(data, 'model_dump') else data.dict(exclude_unset=True)

        cache_key = response_cache.key_for("resource_optimize", request_data)
        cached = response_cache.get(cache_key)
        if cached is not None:
            return response_cache.mark_hit(cached)

        result = solver.optimize(request_data)

        if result.get("summary", {}).get("error"):
            return {
                **result,
                "status": "degraded",
                "degraded": True,
                "empty": True,
                "reason": result["summary"]["error"],
            }

        response = {
            **result,
            "status": "success",
        }
        response_cache.set(cache_key, response)
        return response
    except HTTPException:
        raise
    except Exception as e:
        print(f"[resource/optimize] Error: {e}")
        raise HTTPException(
            status_code=503,
            detail=f"Lỗi khi tối ưu phân bổ nguồn lực: {str(e)}"
        )
