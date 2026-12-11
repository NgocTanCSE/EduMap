# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""Gemini rotation tests for LLMService._chat_generate / _chat_generate_stream.

Stdlib + pytest only — subprocess.run / subprocess.Popen are monkeypatched so
no network is touched. Covers AGENTS §35:
  * key-outer / model-inner rotation (429 on key1+model1 -> key1+model2 -> 200)
  * every pair exhausted -> RuntimeError raise
  * 401/403 kills the whole key (all models parked 600s), next key succeeds
  * success payload parsing (multi-part candidates joined)
  * SYSTEM_PROMPT is prepended into the outgoing request body
  * streaming SSE parsing + rotation
"""

import json
import sys
import time
from pathlib import Path
from types import SimpleNamespace

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import services.llm_service as llm  # noqa: E402  (path set above first)

_ORIG_RUN = llm.subprocess.run
_ORIG_POPEN = llm.subprocess.Popen

KEY1 = "key-one-AAAA"
KEY2 = "key-two-BBBB"
MODEL1 = "gemini-2.5-flash-lite"
MODEL2 = "gemini-2.5-flash"


def make_service(keys=(KEY1, KEY2), models=(MODEL1, MODEL2)):
    """Build an LLMService with test keys/models and a clean breaker map.

    Bypasses __init__ so no env parsing / import-time side effects are needed.
    """
    svc = llm.LLMService.__new__(llm.LLMService)
    svc.gemini_keys = list(keys)
    svc.gemini_models = list(models)
    svc.gemini_timeout = 5.0
    svc.chat_model_name = svc.gemini_models[0]
    svc.has_chat = bool(svc.gemini_keys)
    svc.is_ready = svc.has_chat
    svc._gemini_down = {}
    return svc


def ok_body(text: str) -> str:
    return json.dumps({
        "candidates": [
            {"content": {"role": "model", "parts": [{"text": text}]}, "finishReason": "STOP"}
        ]
    })


def err_body(code: int, status: str, message: str) -> str:
    return json.dumps({"error": {"code": code, "message": message, "status": status}})


def err_obj(code: int, status: str, message: str) -> dict:
    return {"error": {"code": code, "message": message, "status": status}}


def model_of(args):
    """Extract the model slug from curl argv [..., '-X', 'POST', url, ...]."""
    url = args[args.index("POST") + 1]
    return url.split("/models/")[1].split(":")[0]


def key_of(args):
    for i, a in enumerate(args):
        if a == "-H" and args[i + 1].startswith("x-goog-api-key: "):
            return args[i + 1].split(":", 1)[1].strip()
    return None


def sent_payload(args):
    return json.loads(args[args.index("-d") + 1])


def run_script(svc, script):
    """Run _chat_generate with script: {(key, model): response body str}.

    Returns (result, calls) — calls are the argv of each curl invocation.
    """
    calls = []

    def fake_run(args, **kwargs):
        calls.append(args)
        body = script[(key_of(args), model_of(args))]
        return SimpleNamespace(returncode=0, stdout=body, stderr="")

    llm.subprocess.run = fake_run
    try:
        result = svc._chat_generate("prompt test", temperature=0.5, max_tokens=256, top_p=0.9)
    finally:
        llm.subprocess.run = _ORIG_RUN
    return result, calls


class _FakeProc:
    def __init__(self, lines):
        self.stdout = iter(lines)
        self.killed = False

    def kill(self):
        self.killed = True


def sse_line(obj):
    return "data: " + json.dumps(obj) + "\n"


# ---------------------------------------------------------------------------
# _chat_generate — rotation
# ---------------------------------------------------------------------------

def test_rotation_429_falls_to_next_model_same_key():
    svc = make_service()
    script = {
        (KEY1, MODEL1): err_body(429, "RESOURCE_EXHAUSTED", "quota rate limit"),
        (KEY1, MODEL2): ok_body("tra loi tu gemini"),
    }
    result, calls = run_script(svc, script)

    assert result == "tra loi tu gemini"
    # key-outer / model-inner: both attempts stayed on key1.
    assert [(key_of(a), model_of(a)) for a in calls] == [
        (KEY1, MODEL1),
        (KEY1, MODEL2),
    ]
    # the rate-limited pair is parked for ~120s on the breaker map.
    assert svc._gemini_down[(KEY1, MODEL1)] > time.monotonic() + 100
    assert (KEY1, MODEL2) not in svc._gemini_down


def test_429_then_next_key_when_single_model():
    """One model only: a 429 parks the pair, the loop must move to key2."""
    svc = make_service(models=(MODEL1,))
    script = {
        (KEY1, MODEL1): err_body(429, "RESOURCE_EXHAUSTED", "rpm"),
        (KEY2, MODEL1): ok_body("from key two"),
    }
    result, calls = run_script(svc, script)

    assert result == "from key two"
    assert [(key_of(a), model_of(a)) for a in calls] == [(KEY1, MODEL1), (KEY2, MODEL1)]


def test_exhausted_raises_quota_error():
    svc = make_service(keys=(KEY1,), models=(MODEL1, MODEL2))
    script = {
        (KEY1, MODEL1): err_body(429, "RESOURCE_EXHAUSTED", "quota"),
        (KEY1, MODEL2): err_body(429, "RESOURCE_EXHAUSTED", "quota"),
    }
    with pytest.raises(RuntimeError, match="quota exhausted"):
        run_script(svc, script)


def test_401_kills_whole_key_then_key2_succeeds():
    svc = make_service()
    calls = []

    def fake_run(args, **kwargs):
        k, m = key_of(args), model_of(args)
        calls.append((k, m))
        if k == KEY1:
            body = err_body(403, "PERMISSION_DENIED", "API key not valid")
        else:
            body = ok_body("from key two")
        return SimpleNamespace(returncode=0, stdout=body, stderr="")

    llm.subprocess.run = fake_run
    try:
        result = svc._chat_generate("hello")
    finally:
        llm.subprocess.run = _ORIG_RUN

    assert result == "from key two"
    # key1 abandoned after its FIRST model failed auth — its second model was
    # never called (key-level break, not model-level continue).
    assert calls == [(KEY1, MODEL1), (KEY2, MODEL1)]
    # every model of the dead key parked for 600s.
    for m in svc.gemini_models:
        assert svc._gemini_down[(KEY1, m)] > time.monotonic() + 300
    assert not any(k == KEY2 for k in svc._gemini_down)


def test_all_keys_dead_raises_runtime_error():
    svc = make_service(keys=(KEY1, KEY2), models=(MODEL1,))

    def fake_run(args, **kwargs):
        return SimpleNamespace(
            returncode=0,
            stdout=err_body(401, "UNAUTHENTICATED", "API key not valid"),
            stderr="",
        )

    llm.subprocess.run = fake_run
    try:
        with pytest.raises(RuntimeError):
            svc._chat_generate("hello")
    finally:
        llm.subprocess.run = _ORIG_RUN


def test_model_404_dropped_key_kept():
    """A 404 model does NOT park the key: model2 on the SAME key still runs."""
    svc = make_service(keys=(KEY1,), models=(MODEL1, MODEL2))
    script = {
        (KEY1, MODEL1): err_body(404, "NOT_FOUND", "models/gemini-2.5-flash-lite is not found"),
        (KEY1, MODEL2): ok_body("model two works"),
    }
    result, calls = run_script(svc, script)

    assert result == "model two works"
    assert [(key_of(a), model_of(a)) for a in calls] == [(KEY1, MODEL1), (KEY1, MODEL2)]
    assert not svc._gemini_down  # 404 parks nothing


# ---------------------------------------------------------------------------
# _chat_generate — payload & parsing
# ---------------------------------------------------------------------------

def test_success_payload_multipart_joined():
    svc = make_service(keys=(KEY1,), models=(MODEL1,))
    body = json.dumps({
        "candidates": [{
            "content": {"parts": [{"text": "part one "}, {"text": "part two"}]},
            "finishReason": "STOP",
        }]
    })
    result, calls = run_script(svc, {(KEY1, MODEL1): body})
    assert result == "part one part two"
    assert len(calls) == 1


def test_system_prompt_prepended_in_payload():
    svc = make_service(keys=(KEY1,), models=(MODEL1,))
    assert svc.SYSTEM_PROMPT, "test assumes a SYSTEM_PROMPT exists"
    result, calls = run_script(svc, {(KEY1, MODEL1): ok_body("x")})

    payload = sent_payload(calls[0])
    sent_text = payload["contents"][0]["parts"][0]["text"]
    assert sent_text == svc.SYSTEM_PROMPT + "\n\n" + "prompt test"

    cfg = payload["generationConfig"]
    assert cfg["temperature"] == 0.5
    assert cfg["maxOutputTokens"] == 256
    assert cfg["topP"] == 0.9
    # no system role — Gemini native body uses a single user content.
    assert [c.get("role") for c in payload["contents"]] == ["user"]


def test_top_p_omitted_when_none_and_defaults():
    svc = make_service(keys=(KEY1,), models=(MODEL1,))
    payload = svc._gemini_payload("hi", temperature=None, max_tokens=None, top_p=None)
    cfg = payload["generationConfig"]
    assert "topP" not in cfg
    assert cfg["temperature"] == 0.7
    assert cfg["maxOutputTokens"] == 1024


def test_bad_json_continues_to_next_model():
    svc = make_service(keys=(KEY1,), models=(MODEL1, MODEL2))
    script = {
        (KEY1, MODEL1): "<html>gateway error</html>",
        (KEY1, MODEL2): ok_body("recovered"),
    }
    result, calls = run_script(svc, script)
    assert result == "recovered"
    assert len(calls) == 2


def test_network_failure_parks_pair_300s_and_raises():
    svc = make_service(keys=(KEY1,), models=(MODEL1,))

    def fake_run(args, **kwargs):
        raise FileNotFoundError("curl")

    llm.subprocess.run = fake_run
    try:
        with pytest.raises(RuntimeError, match="connection failed"):
            svc._chat_generate("hi")
    finally:
        llm.subprocess.run = _ORIG_RUN

    assert svc._gemini_down[(KEY1, MODEL1)] > time.monotonic() + 250


# ---------------------------------------------------------------------------
# _chat_generate_stream
# ---------------------------------------------------------------------------

def test_stream_yields_gemini_sse_chunks():
    svc = make_service(keys=(KEY1,), models=(MODEL1,))
    lines = [
        sse_line({"candidates": [{"content": {"parts": [{"text": "Xin "}]}}]}),
        sse_line({"candidates": [{"content": {"parts": [{"text": "chao"}]}}]}),
    ]

    def fake_popen(args, **kwargs):
        assert ":streamGenerateContent?alt=sse" in args[args.index("POST") + 1]
        assert key_of(args) == KEY1
        return _FakeProc(lines)

    llm.subprocess.Popen = fake_popen
    try:
        chunks = list(svc._chat_generate_stream("hi"))
    finally:
        llm.subprocess.Popen = _ORIG_POPEN

    assert chunks == ["Xin ", "chao"]


def test_stream_rotation_after_429():
    svc = make_service(keys=(KEY1,), models=(MODEL1, MODEL2))

    def fake_popen(args, **kwargs):
        if model_of(args) == MODEL1:
            return _FakeProc([sse_line(err_obj(429, "RESOURCE_EXHAUSTED", "rpm"))])
        return _FakeProc([
            sse_line({"candidates": [{"content": {"parts": [{"text": "ok-stream"}]}}]}),
        ])

    llm.subprocess.Popen = fake_popen
    try:
        chunks = list(svc._chat_generate_stream("hi"))
    finally:
        llm.subprocess.Popen = _ORIG_POPEN

    assert chunks == ["ok-stream"]
    assert (KEY1, MODEL1) in svc._gemini_down


def test_stream_raises_when_everything_exhausted():
    svc = make_service(keys=(KEY1,), models=(MODEL1,))

    def fake_popen(args, **kwargs):
        return _FakeProc([sse_line(err_obj(429, "RESOURCE_EXHAUSTED", "rpm"))])

    llm.subprocess.Popen = fake_popen
    try:
        with pytest.raises(RuntimeError):
            list(svc._chat_generate_stream("hi"))
    finally:
        llm.subprocess.Popen = _ORIG_POPEN


# ---------------------------------------------------------------------------
# contract guards
# ---------------------------------------------------------------------------

def test_no_key_raises():
    svc = make_service(keys=(), models=(MODEL1,))
    assert svc.has_chat is False
    with pytest.raises(RuntimeError, match="GEMINI_API_KEYS"):
        svc._chat_generate("hi")
    with pytest.raises(RuntimeError, match="GEMINI_API_KEYS"):
        list(svc._chat_generate_stream("hi"))


def test_external_attribute_names_preserved():
    """routers/system.py + offline/tutor.py read these — do not rename."""
    svc = make_service()
    assert svc.chat_model_name == svc.gemini_models[0]
    assert svc.has_chat is True
    assert svc.is_ready is True
    assert isinstance(svc._gemini_down, dict)
