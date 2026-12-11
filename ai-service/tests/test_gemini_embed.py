# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""Gemini embedding rotation tests for VectorStoreService._gemini_embed_raw.

Stdlib + pytest only — subprocess.run is monkeypatched so no network is
touched. Covers the Jina -> Gemini migration (AGENTS §35):
  * batchEmbedContents success: payload shape + 2 vectors parsed in order
  * 429/RESOURCE_EXHAUSTED on key1 -> key2 succeeds, key1 parked 120s
  * every key rate-limited -> RuntimeError ("quota exhausted")
  * 401 bad key -> key parked 600s, next key succeeds
  * no key -> RuntimeError (query-only contract, same as the Jina era)
  * text-embedding-004 branch: no outputDimensionality in the payload
  * gemini-embedding-001 branch: outputDimensionality = GEMINI_EMBED_DIM
  * >GEMINI_BATCH_MAX inputs are split into multiple 100-cap calls
  * network failure parks every key 300s and raises
"""

import json
import sys
import time
from pathlib import Path
from types import SimpleNamespace

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import services.vector_store as vs  # noqa: E402  (path set above first)

_ORIG_RUN = vs.subprocess.run

KEY1 = "key-one-AAAA"
KEY2 = "key-two-BBBB"


def make_service(keys=(KEY1, KEY2), model="gemini-embedding-001", dim=768):
    """Build a VectorStoreService with test keys/model and a clean breaker map.

    Bypasses __init__ so no env parsing / ChromaDB init is needed (mirrors
    tests/test_gemini_provider.py::make_service).
    """
    svc = vs.VectorStoreService.__new__(vs.VectorStoreService)
    svc.gemini_keys = list(keys)
    svc.gemini_embed_model = model
    svc.embed_dim = dim
    svc.gemini_timeout = 5.0
    svc.has_gemini_api = bool(svc.gemini_keys)
    svc._gemini_embed_down = {}
    return svc


def ok_body(n: int, dim: int = 4) -> str:
    """Success payload: ``{"embeddings": [{"values": [...]}, ...]}`` (n items)."""
    return json.dumps({"embeddings": [{"values": [float(i)] * dim} for i in range(n)]})


def err_body(code: int, status: str, message: str) -> str:
    return json.dumps({"error": {"code": code, "message": message, "status": status}})


def key_of(args):
    for i, a in enumerate(args):
        if a == "-H" and args[i + 1].startswith("x-goog-api-key: "):
            return args[i + 1].split(":", 1)[1].strip()
    return None


def url_of(args):
    return args[args.index("POST") + 1]


def sent_payload(args):
    return json.loads(args[args.index("-d") + 1])


def run_raw(svc, inputs, script):
    """Run _gemini_embed_raw with script: {key: response body str}.

    Returns (result, calls) — calls are the argv of each curl invocation.
    """
    calls = []

    def fake_run(args, **kwargs):
        calls.append(args)
        return SimpleNamespace(returncode=0, stdout=script[key_of(args)], stderr="")

    vs.subprocess.run = fake_run
    try:
        result = svc._gemini_embed_raw(list(inputs))
    finally:
        vs.subprocess.run = _ORIG_RUN
    return result, calls


# ---------------------------------------------------------------------------
# success path — payload + parsing
# ---------------------------------------------------------------------------

def test_batch_success_parses_two_vectors_in_order():
    svc = make_service()
    vectors, calls = run_raw(svc, ["van mot", "van hai"], {KEY1: ok_body(2)})

    assert len(calls) == 1
    assert key_of(calls[0]) == KEY1
    assert ":batchEmbedContents" in url_of(calls[0])
    assert url_of(calls[0]).endswith("models/gemini-embedding-001:batchEmbedContents")
    assert len(vectors) == 2
    assert vectors[0] == [0.0, 0.0, 0.0, 0.0]
    assert vectors[1] == [1.0, 1.0, 1.0, 1.0]


def test_payload_is_docs_shape_with_output_dimensionality():
    svc = make_service(dim=768)
    payload = svc._gemini_embed_payload(["hello", "world"])

    assert len(payload["requests"]) == 2
    for i, req in enumerate(payload["requests"]):
        assert req["model"] == "models/gemini-embedding-001"
        assert req["content"]["parts"][0]["text"] == ("hello" if i == 0 else "world")
        assert req["outputDimensionality"] == 768


def test_payload_text_embedding_004_omits_output_dimensionality():
    """Legacy branch: text-embedding-004 has no outputDimensionality support."""
    svc = make_service(model="text-embedding-004")
    payload = svc._gemini_embed_payload(["hello"])

    assert payload["requests"][0]["model"] == "models/text-embedding-004"
    assert "outputDimensionality" not in payload["requests"][0]
    assert payload["requests"][0]["content"]["parts"][0]["text"] == "hello"


def test_text_embedding_004_uses_same_plural_endpoint_but_content_field():
    """004 still goes through :batchEmbedContents (the singular
    :batchEmbedContent returns 404 — probed live 2026-12-03), only the body
    shape differs: no outputDimensionality."""
    svc = make_service(model="text-embedding-004")
    vectors, calls = run_raw(svc, ["mot"], {KEY1: ok_body(1)})

    assert ":batchEmbedContents" in url_of(calls[0])
    body = sent_payload(calls[0])
    assert "outputDimensionality" not in body["requests"][0]
    assert len(vectors) == 1


# ---------------------------------------------------------------------------
# rotation: 429 -> next key, all out -> raise
# ---------------------------------------------------------------------------

def test_429_key1_then_key2_ok_parks_key1_120s():
    svc = make_service()
    script = {
        KEY1: err_body(429, "RESOURCE_EXHAUSTED", "quota rate limit"),
        KEY2: ok_body(1),
    }
    vectors, calls = run_raw(svc, ["mot"], script)

    assert len(vectors) == 1
    assert [key_of(a) for a in calls] == [KEY1, KEY2]
    assert svc._gemini_embed_down[KEY1] > time.monotonic() + 100
    assert KEY2 not in svc._gemini_embed_down


def test_all_keys_rate_limited_raises_quota_error():
    svc = make_service()
    script = {
        KEY1: err_body(429, "RESOURCE_EXHAUSTED", "quota rate limit"),
        KEY2: err_body(429, "RESOURCE_EXHAUSTED", "quota rate limit"),
    }
    with pytest.raises(RuntimeError, match="quota exhausted"):
        run_raw(svc, ["mot"], script)
    # both keys parked 120s
    now = time.monotonic()
    assert svc._gemini_embed_down[KEY1] > now + 100
    assert svc._gemini_embed_down[KEY2] > now + 100


def test_401_bad_key_parked_600s_key2_succeeds():
    svc = make_service()
    script = {
        KEY1: err_body(400, "INVALID_ARGUMENT", "API key not valid."),
        KEY2: ok_body(1),
    }
    vectors, calls = run_raw(svc, ["mot"], script)

    assert len(vectors) == 1
    assert [key_of(a) for a in calls] == [KEY1, KEY2]
    # auth failure parks the WHOLE key for 10 minutes
    assert svc._gemini_embed_down[KEY1] > time.monotonic() + 550


def test_parked_key_skipped_on_next_call():
    svc = make_service()
    svc._gemini_embed_down[KEY1] = time.monotonic() + 120
    vectors, calls = run_raw(svc, ["mot"], {KEY2: ok_body(1)})

    assert len(vectors) == 1
    assert [key_of(a) for a in calls] == [KEY2]


def test_all_keys_parked_raises_immediately_without_curl():
    svc = make_service()
    svc._gemini_embed_down[KEY1] = time.monotonic() + 120
    svc._gemini_embed_down[KEY2] = time.monotonic() + 120

    calls = []

    def fake_run(args, **kwargs):
        calls.append(args)
        return SimpleNamespace(returncode=0, stdout="{}", stderr="")

    vs.subprocess.run = fake_run
    try:
        with pytest.raises(RuntimeError, match="cooling down"):
            svc._gemini_embed_raw(["mot"])
    finally:
        vs.subprocess.run = _ORIG_RUN
    assert calls == []


# ---------------------------------------------------------------------------
# contracts: no key / network / model
# ---------------------------------------------------------------------------

def test_no_key_raises_runtime_error_query_only():
    """No GEMINI_API_KEYS -> query-only mode, exactly like the Jina era."""
    svc = make_service(keys=())
    with pytest.raises(RuntimeError, match="GEMINI_API_KEYS not set"):
        svc._gemini_embed_raw(["mot"])
    assert svc.has_embedding is False


def test_network_failure_parks_all_keys_300s_and_raises():
    svc = make_service()

    def fake_run(args, **kwargs):
        raise OSError("network unreachable")

    vs.subprocess.run = fake_run
    try:
        with pytest.raises(RuntimeError, match="connection failed"):
            svc._gemini_embed_raw(["mot"])
    finally:
        vs.subprocess.run = _ORIG_RUN
    now = time.monotonic()
    assert svc._gemini_embed_down[KEY1] > now + 250
    assert svc._gemini_embed_down[KEY2] > now + 250


def test_model_not_found_raises_for_every_key():
    """404 = the embed model itself is missing — not a key problem, raise fast."""
    svc = make_service()
    script = {
        KEY1: err_body(404, "NOT_FOUND", "models/nope-001 is not found"),
        KEY2: err_body(404, "NOT_FOUND", "models/nope-001 is not found"),
    }
    with pytest.raises(RuntimeError, match="model not found"):
        run_raw(svc, ["mot"], script)
    # keys are NOT punished for a missing model
    assert svc._gemini_embed_down == {}


# ---------------------------------------------------------------------------
# >100 inputs are split into 100-cap chunks (batchEmbedContents API limit)
# ---------------------------------------------------------------------------

def test_large_batch_is_chunked_into_multiple_calls():
    svc = make_service()
    n = vs.VectorStoreService.GEMINI_BATCH_MAX + 50  # 150 -> 2 calls
    inputs = [f"doc {i}" for i in range(n)]

    calls = []

    def fake_run(args, **kwargs):
        calls.append(args)
        payload = sent_payload(args)
        return SimpleNamespace(
            returncode=0,
            stdout=ok_body(len(payload["requests"])),
            stderr="",
        )

    vs.subprocess.run = fake_run
    try:
        vectors = svc._gemini_embed_raw(inputs)
    finally:
        vs.subprocess.run = _ORIG_RUN

    assert len(calls) == 2
    assert len(vectors) == n
    first, second = (sent_payload(a)["requests"] for a in calls)
    assert len(first) == vs.VectorStoreService.GEMINI_BATCH_MAX
    assert len(second) == 50
    # order preserved across chunks
    assert vectors[0][0] == 0.0
    assert vectors[100][0] == 0.0   # first item of chunk 2
    assert vectors[n - 1][0] == 49.0
