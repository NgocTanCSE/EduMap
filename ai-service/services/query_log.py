# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""
query_log.py — anonymised logging of AI chat turns for the Question Gap report.

Before this module nothing ever wrote to `query_logs`, so
`QuestionGapAnalyzer` (routers/question_gaps.py, Idea #17) always read zero rows
and returned an empty report. This writer records one row per completed chat turn:

  user_id_hash        SHA-256 hex of the real user id (never the raw id)
  query_text          the user's question
  retrieved_doc_count number of RAG source documents returned
  retrieval_status    "success" | "partial" | "failed"
  response_text       the AI reply (for clustering / quality analysis)
  response_quality    crude 0..1 heuristic (see _quality)

It never raises: a logging failure must not break the chat response. The row is
written through the shared Postgres bridge (services/pg.py) with an unnamed
statement, so PgBouncer transaction mode is fine.
"""

from __future__ import annotations

import hashlib
import os
from typing import Optional, Sequence

try:
    from services import pg  # type: ignore
except Exception:  # pragma: no cover - import guard
    pg = None  # type: ignore


def hash_user(user_id: Optional[str]) -> Optional[str]:
    """Stable, non-reversible user key. Returns None for anonymous callers."""
    if not user_id:
        return None
    digest = hashlib.sha256(str(user_id).encode("utf-8")).hexdigest()
    return digest


def classify_retrieval(doc_count: int, degraded: bool) -> str:
    if degraded:
        return "failed"
    if doc_count <= 0:
        return "failed"
    if doc_count < 2:
        return "partial"
    return "success"


def _quality(reply: str, doc_count: int, degraded: bool) -> float:
    """Cheap confidence proxy, deliberately conservative (0..1).

    It is not a model score — it only separates an obvious non-answer (empty,
    error, "chưa có dữ liệu") from a substantive reply that had sources. The
    Question Gap analyzer uses it to flag turns below 0.30 as gaps.
    """
    text = (reply or "").strip()
    if not text:
        return 0.0
    if degraded:
        return 0.1
    lowered = text.lower()
    non_answers = (
        "chưa có dữ liệu",
        "không tìm thấy dữ liệu",
        "hệ thống ai đang gặp sự cố",
        "vui lòng thử lại",
    )
    if any(marker in lowered for marker in non_answers):
        return 0.2
    base = 0.5
    if doc_count >= 2:
        base += 0.3
    elif doc_count == 1:
        base += 0.15
    if len(text) >= 120:
        base += 0.1
    return round(min(1.0, base), 3)


def record_turn(
    user_id: Optional[str],
    query_text: str,
    reply: str,
    sources: Optional[Sequence[dict]] = None,
    degraded: bool = False,
) -> bool:
    """Write one anonymised query-log row. Returns True when the insert ran.

    Never raises: a bad connection or a missing `query_logs` table just returns
    False so the chat reply is unaffected.
    """
    if not query_text or not query_text.strip():
        return False
    if pg is None or not hasattr(pg, "is_postgres") or not pg.is_postgres():
        return False
    if not hasattr(pg, "execute") or not getattr(pg, "configured", lambda: False)():
        return False

    doc_count = len(sources or [])
    status = classify_retrieval(doc_count, degraded)
    quality = _quality(reply, doc_count, degraded)
    sql = (
        "INSERT INTO query_logs "
        "(user_id_hash, query_text, retrieved_doc_count, retrieval_status, response_text, response_quality) "
        "VALUES (%s, %s, %s, %s, %s, %s)"
    )
    params = (
        hash_user(user_id),
        query_text[:2000],
        doc_count,
        status,
        (reply or "")[:8000],
        quality,
    )
    try:
        return bool(pg.execute(sql, params))
    except Exception as exc:  # noqa: BLE001
        print(f"[query_log] failed to record turn: {exc}")
        return False


def ttl_days() -> int:
    return int(os.getenv("QUERY_LOGS_TTL_DAYS", "30"))
