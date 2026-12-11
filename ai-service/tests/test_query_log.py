# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""Unit tests for services/query_log.py (the Question Gap report's input)."""

import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "ai-service"))

from services import query_log  # noqa: E402


def test_hash_user_is_sha256_and_stable():
    assert query_log.hash_user(None) is None
    assert query_log.hash_user("") is None
    a = query_log.hash_user("user-1")
    assert a == query_log.hash_user("user-1")
    assert len(a) == 64
    assert a != query_log.hash_user("user-2")


def test_hash_user_never_returns_raw_id():
    raw = "alice@example.com"
    assert raw not in query_log.hash_user(raw)


def test_classify_retrieval():
    assert query_log.classify_retrieval(0, False) == "failed"
    assert query_log.classify_retrieval(3, True) == "failed"
    assert query_log.classify_retrieval(1, False) == "partial"
    assert query_log.classify_retrieval(2, False) == "success"
    assert query_log.classify_retrieval(5, False) == "success"


def test_quality_bounds():
    assert query_log._quality("", 3, False) == 0.0
    assert 0.0 <= query_log._quality("Hệ thống AI đang gặp sự cố. Vui lòng thử lại.", 0, False) <= 0.25
    assert query_log._quality("Không tìm thấy dữ liệu liên quan.", 0, False) <= 0.25
    good = query_log._quality("x" * 200, 3, False)
    assert good >= 0.85
    assert query_log._quality("x" * 200, 3, False) <= 1.0


def test_record_turn_rejects_blank_query():
    assert query_log.record_turn("u", "   ", "reply", []) is False
    assert query_log.record_turn("u", "", "reply", []) is False
