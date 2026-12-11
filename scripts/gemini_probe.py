#!/usr/bin/env python3

# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

"""Kiểm tra model Gemini nào khả dụng + đo quota thật — dùng với key MỚI.

Quota Gemini tính THEO PROJECT và THEO MODEL (docs chính thức
ai.google.dev/gemini-api/docs/rate-limits), nên 3 key khác project =
3 quota riêng, và model này hết không ảnh hưởng model kia. Script này
trả lời đúng 2 câu: (1) model nào sống, (2) mỗi key/model chịu được
bao nhiêu request/phút thật.

Dùng:
  GEMINI_API_KEYS="key1,key2,key3" python3 scripts/gemini_probe.py
  # hoặc: python3 scripts/gemini_probe.py --keys key1,key2

Không in key ra log. Kết quả JSON ở cuối (dán vào file nếu muốn).
"""
import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request

BASE = "https://generativelanguage.googleapis.com/v1beta/models"
PROMPT = "Reply with the single word: ok"

# Model ứng viên (flash-lite = RPD cao nhất, flash = cân bằng, pro = mạnh).
CANDIDATE_MODELS = [
    "gemini-2.0-flash",
    "gemini-2.5-flash",
    "gemini-2.5-flash-lite",
    "gemini-1.5-flash",
    "gemini-1.5-flash-8b",
]
# Model embed ứng viên (RAG/EduMap).
CANDIDATE_EMBED = [
    "text-embedding-004",
    "gemini-embedding-001",
]


def _req(url, key, payload=None, timeout=20):
    """Trả (status, body_dict). Không raise — mọi lỗi HTTP trả về tuple."""
    headers = {"x-goog-api-key": key, "Content-Type": "application/json"}
    data = json.dumps(payload).encode() if payload is not None else None
    req = urllib.request.Request(url, data=data, headers=headers, method="POST" if data else "GET")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.status, json.loads(r.read().decode(errors="replace") or "{}")
    except urllib.error.HTTPError as e:
        try:
            body = json.loads(e.read().decode(errors="replace") or "{}")
        except Exception:
            body = {}
        return e.code, body
    except Exception as e:
        return 0, {"error": {"message": f"{type(e).__name__}: {e}"}}


def gen(key, model):
    url = f"{BASE}/{model}:generateContent"
    payload = {"contents": [{"parts": [{"text": PROMPT}]}]}
    status, body = _req(url, key, payload)
    msg = ""
    if status not in (200,):
        err = body.get("error") or {}
        msg = str(err.get("message", ""))[:120]
        status_txt = err.get("status", str(status))
    else:
        status_txt = "OK"
    return status, status_txt, msg


def embed(key, model, text="kiểm tra embedding EduMap"):
    url = f"{BASE}/{model}:embedContent"
    payload = {"model": f"models/{model}", "content": {"parts": [{"text": text}]}}
    status, body = _req(url, key, payload)
    if status == 200:
        return status, "OK", ""
    err = body.get("error") or {}
    return status, str(err.get("status", status)), str(err.get("message", ""))[:120]


def measure_rpm(key, model, cap=25):
    """Gọi nhanh tới khi 429 hoặc hết cap → trả (rpm_thuc_do, ly_do_dung)."""
    calls = 0
    t0 = time.monotonic()
    reason = "cap"
    for _ in range(cap):
        status, status_txt, _ = gen(key, model)
        calls += 1
        if status == 429 or "RESOURCE_EXHAUSTED" in status_txt:
            reason = "429"
            break
        if status != 200:
            reason = status_txt
            break
        time.sleep(0.5)
    elapsed = max(time.monotonic() - t0, 1.0)
    return round(calls / elapsed * 60), reason


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--keys", default=os.environ.get("GEMINI_API_KEYS", ""))
    ap.add_argument("--rpm-cap", type=int, default=25, help="số call tối đa khi đo RPM")
    ap.add_argument("--skip-rpm", action="store_true", help="chỉ test availability, không đo RPM")
    args = ap.parse_args()

    keys = [k.strip() for k in args.keys.split(",") if k.strip()]
    if not keys:
        print("Thiếu key. Dùng GEMINI_API_KEYS=key1,key2 hoặc --keys")
        sys.exit(1)

    print(f"Probe {len(keys)} key(s) — key chỉ hiện 8 ký tự đầu…\n")
    report = {"generated_at": time.strftime("%Y-%m-%d %H:%M:%S"), "keys": []}

    for i, key in enumerate(keys, 1):
        print(f"== Key {i} ({key[:8]}…) ==")
        entry = {"key_prefix": key[:8], "chat_models": {}, "embed_models": {}, "rpm": {}}

        for m in CANDIDATE_MODELS:
            status, st_txt, msg = gen(key, m)
            mark = "OK " if status == 200 else "FAIL"
            print(f"  [{mark}] chat {m:30} {status} {st_txt} {msg if status != 200 else ''}")
            entry["chat_models"][m] = {"status": status, "detail": st_txt}

        for m in CANDIDATE_EMBED:
            status, st_txt, msg = embed(key, m)
            mark = "OK " if status == 200 else "FAIL"
            print(f"  [{mark}] embed {m:30} {status} {st_txt} {msg if status != 200 else ''}")
            entry["embed_models"][m] = {"status": status, "detail": st_txt}

        if not args.skip_rpm:
            usable = [m for m, r in entry["chat_models"].items() if r["status"] == 200]
            if usable:
                m = usable[0]
                print(f"  đo RPM với {m} (tối đa {args.rpm_cap} call)…")
                rpm, why = measure_rpm(key, m, cap=args.rpm_cap)
                print(f"  -> RPM thực đo ≈ {rpm} (dừng: {why})")
                entry["rpm"][m] = {"rpm": rpm, "stopped_by": why}

        report["keys"].append(entry)
        print()

    print("=== JSON ===")
    print(json.dumps(report, indent=2, ensure_ascii=False))
    print(
        "\nGợi ý: model đạt RPM cao nhất/đứng được cap = default cho chat; "
        "model embed OK = EMBED model. 3 key phải tạo từ 3 PROJECT khác nhau "
        "mới nhân quota (docs: quota per-project)."
    )


if __name__ == "__main__":
    main()
