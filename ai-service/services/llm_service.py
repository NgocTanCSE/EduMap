# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

import os
import time
import asyncio
import json
import ssl
import io
import hashlib
import re
import subprocess
import sqlite3
import urllib.request
import urllib.error
import urllib.parse
from dotenv import load_dotenv
from typing import List, Any, Optional, Dict, Tuple

try:
    import requests
except ImportError:
    requests = None
try:
    from services.cache_service import cache_service
except Exception as e:
    print(f"Cache service import failed: {e}")
    class _NoOpCache:
        def get(self, *a, **k):
            return None
        def set(self, *a, **k):
            pass
    cache_service = _NoOpCache()
try:
    from services import pg as _pg
except Exception:
    _pg = None
try:
    from models.career_models import CareerAnalysisRequest
except Exception:
    CareerAnalysisRequest = None
try:
    from models.chat_models import ChatRequest, ChatResponse, ChatMessage
except Exception:
    ChatRequest = None
    ChatResponse = None
    ChatMessage = None
try:
    from models.learning_models import LearningPathRequest
except Exception:
    LearningPathRequest = None
try:
    from models.library_models import MaterialSummaryRequest
except Exception:
    MaterialSummaryRequest = None
try:
    from models.mentor_models import MatchRequest
except Exception:
    MatchRequest = None
try:
    from models.geo_models import GeoDensityAnalysisRequest
except Exception:
    GeoDensityAnalysisRequest = None

load_dotenv()



import os as _os
_load_paths = [
    _os.path.join(_os.path.dirname(__file__), '..', '..', '.env'),
    _os.path.join(_os.path.dirname(__file__), '..', '.env'),
]
for _p in _load_paths:
    if _os.path.exists(_p):
        load_dotenv(_p, override=False)
        break







_MD_FENCE_RE = re.compile(r"```[a-zA-Z0-9_+.-]*\n?")
_MD_INLINE_CODE_RE = re.compile(r"`([^`\n]+)`")
_MD_HEADING_RE = re.compile(r"^\s{0,3}#{1,6}\s*", re.M)
_MD_HR_RE = re.compile(r"^\s{0,3}([-*_])(?:\s*\1){2,}\s*$", re.M)
_MD_LINK_RE = re.compile(r"\[([^\]\n]+)\]\(([^)\s]+)\)")
_MD_BOLD_RE = re.compile(r"(\*\*\*|\*\*|__)(?=\S)(.+?)(?<=\S)\1", re.S)
_MD_ITALIC_STAR_RE = re.compile(r"(?<![\w*])\*(?=\S)([^*\n]+?)(?<=\S)\*(?![\w*])")
_MD_ITALIC_UNDERSCORE_RE = re.compile(r"(?<![\w_])_(?=\S)([^_\n]+?)(?<=\S)_(?![\w_])")
_MD_STRIKE_RE = re.compile(r"~~(.+?)~~", re.S)
_MD_BULLET_RE = re.compile(r"^(\s*)[*+-]\s+", re.M)


def _strip_markdown(text: str) -> str:
    """Remove markdown markers from model output.

    EduMap renders chat in a plain-text bubble (``whitespace-pre-wrap``, no
    markdown parser), so ``**đậm**``, ``
    and ``[chữ](url)`` links used to show up literally as ``***`` noise in the
    UI. This flattens the text while keeping the structure a reader needs:
    headings/bullets survive as plain lines, links keep their label + URL.

    Idempotent and safe on non-markdown text (Vietnamese diacritics pass
    through untouched).
    """
    if not text:
        return text or ""

    out = text.replace("\r\n", "\n")


    out = _MD_FENCE_RE.sub("", out)

    out = _MD_INLINE_CODE_RE.sub(r"\1", out)

    out = _MD_HEADING_RE.sub("", out)

    out = _MD_HR_RE.sub("", out)

    out = _MD_LINK_RE.sub(lambda m: f"{m.group(1)} ({m.group(2)})", out)

    out = _MD_BOLD_RE.sub(r"\2", out)
    out = _MD_STRIKE_RE.sub(r"\1", out)
    out = _MD_ITALIC_STAR_RE.sub(r"\1", out)
    out = _MD_ITALIC_UNDERSCORE_RE.sub(r"\1", out)

    out = _MD_BULLET_RE.sub(lambda m: f"{m.group(1)}• ", out)

    out = re.sub(r"\n{3,}", "\n\n", out)
    return out.strip()


class LLMService:
    SYSTEM_PROMPT = (
        "Bạn là trợ lý học tập của EduMap DNTU. Trả lời bằng tiếng Việt, "
        "ngắn gọn, đúng trọng tâm, dùng văn bản thuần."
    )

    def __init__(self):






        self.gemini_keys = [
            k.strip()
            for k in os.getenv(
                "GEMINI_API_KEYS", os.getenv("GEMINI_API_KEY", "")
            ).split(",")
            if k.strip()
        ]
        self.gemini_models = [
            m.strip()
            for m in os.getenv(
                "GEMINI_MODELS", "gemini-2.5-flash-lite,gemini-2.5-flash"
            ).split(",")
            if m.strip()
        ] or ["gemini-2.5-flash-lite", "gemini-2.5-flash"]
        self.gemini_timeout = float(os.getenv("GEMINI_TIMEOUT_SECONDS", "20"))
        # External attribute names — routers/system.py + offline/tutor.py read
        # these; do not rename. models/chat import below is a different module.
        self.chat_model_name = self.gemini_models[0]
        self.has_chat = bool(self.gemini_keys)

        # Circuit breaker per (key, model): monotonic-until timestamp.
        # 429 parks the pair 120s (per-minute quota), a dead key parks ALL of
        # its models 600s, a network failure parks the pair 300s (AGENTS §3).
        self._gemini_down: Dict[Tuple[str, str], float] = {}

        self.is_ready = self.has_chat
        if self.has_chat:
            print(
                f"INFO: Gemini provider configured "
                f"(models={','.join(self.gemini_models)}, keys={len(self.gemini_keys)})"
            )
        else:
            print("INFO: GEMINI_API_KEYS not set — chat falls back to templates.")
        print("INFO: LLM provider chain: Gemini -> template")

        self.adzuna_app_id = os.getenv("ADZUNA_APP_ID")
        self.adzuna_app_key = os.getenv("ADZUNA_APP_KEY")
        self.adzuna_country = os.getenv("ADZUNA_COUNTRY", "us")
        self.has_adzuna = bool(self.adzuna_app_id) and bool(self.adzuna_app_key)
        self.sqlite_path = os.getenv("DB_SQLITE_PATH", "/app/frontend/public/edumap.db")
        self._resolved_db_path = None
        if self.has_adzuna:
            print(f"INFO: Adzuna API configured (country={self.adzuna_country}). LLM-independent market trends enabled.")
        else:
            print("INFO: Adzuna API not configured (set ADZUNA_APP_ID + ADZUNA_APP_KEY). Will use the local jobs table for market trends.")



        self._response_cache: Dict[str, str] = {}
        self._response_cache_meta: Dict[str, float] = {}
        self._response_cache_max = int(os.getenv("RESPONSE_CACHE_MAX", "2048"))
        self._response_cache_ttl = float(
            os.getenv("RESPONSE_CACHE_TTL_SECONDS", "86400")
        )
        self._response_cache_hits = 0
        self._response_cache_misses = 0
        print(
            f"INFO: Response cache: max={self._response_cache_max}, "
            f"ttl={int(self._response_cache_ttl)}s ..."
        )






    @staticmethod
    def _gemini_mark_down(store: Dict[Tuple[str, str], float], key: str, model: str, seconds: float) -> None:
        """Park one (key, model) pair for `seconds` on the shared breaker map."""
        store[(key, model)] = time.monotonic() + seconds

    @staticmethod
    def _gemini_extract_error(data: Any) -> tuple:
        """Pull (http_code, gstatus, message) out of a Gemini error body.

        Shape: {"error": {"code": 429, "message": "...", "status": "RESOURCE_EXHAUSTED"}}.
        A success payload (no "error" key) returns (0, "", "") so callers
        never mistake candidates text for an error message.
        """
        if not isinstance(data, dict) or "error" not in data:
            return 0, "", ""
        err = data.get("error")
        if isinstance(err, dict):
            raw_code = err.get("code")
            try:
                code = int(raw_code)
            except (TypeError, ValueError):
                code = 0
            return code, str(err.get("status") or ""), str(err.get("message") or "")
        if isinstance(err, str):
            return 0, "", err
        return 0, "", ""

    @staticmethod
    def _gemini_extract_text(data: Any, strip: bool = True) -> str:
        """Join every part text of candidates[0] (promptFeedback-only bodies -> "").

        ``strip=False`` is for streaming: stripping each part individually would
        eat the trailing space that separates two consecutive chunks.
        """
        if not isinstance(data, dict):
            return ""
        try:
            candidates = data.get("candidates") or []
            parts = (candidates[0].get("content") or {}).get("parts") or []
            text = "".join(
                str(p.get("text") or "") for p in parts if isinstance(p, dict)
            )
            return text.strip() if strip else text
        except (IndexError, AttributeError, TypeError):
            return ""

    def _gemini_payload(self, prompt: str, temperature=0.7, max_tokens=None, top_p=None) -> dict:
        """Gemini generateContent body. SYSTEM_PROMPT is prepended into the user
        text (no system_instruction) so behaviour matches the old chat-message
        shape exactly."""
        full_prompt = prompt
        system = getattr(self, "SYSTEM_PROMPT", None)
        if system:
            full_prompt = f"{system}\n\n{prompt}"
        generation_config: Dict[str, Any] = {
            "temperature": float(temperature if temperature is not None else 0.7),
            "maxOutputTokens": int(max_tokens or 1024),
        }
        if top_p is not None:
            generation_config["topP"] = float(top_p)
        return {
            "contents": [{"role": "user", "parts": [{"text": full_prompt}]}],
            "generationConfig": generation_config,
        }

    @staticmethod
    def _gemini_classify(code: int, gstatus: str, message: str) -> str:
        """Bucket a Gemini error into: auth | quota | notfound | other."""
        low = (message + " " + gstatus).lower()
        if code in (401, 403) or "api key not valid" in low or "permission_denied" in low or "api_key_invalid" in low:
            return "auth"
        if code == 429 or "resource_exhausted" in low or "rate limit" in low or "quota" in low:
            return "quota"
        if code == 404 or "not found" in low:
            return "notfound"
        return "other"

    @staticmethod
    def _no_key_message() -> str:
        return "GEMINI_API_KEYS not set — cannot generate text."

    def _chat_generate(self, prompt: str, temperature=0.7, max_tokens=None, top_p=None) -> str:
        """Call the Gemini native API (generateContent) through ``curl``.

        Requests go through ``curl --ipv4 --insecure`` for the same container
        IPv6/TLS reason as every other outbound call. Auth is the
        ``x-goog-api-key`` header (never a query param, so keys do not leak
        into proxy logs).

        Rotation: key-outer / model-inner — every model of key1 is tried
        before touching key2, so quota is drained key by key and all 3 keys
        keep their per-minute budget for longer (AGENTS §35). Pairs parked on
        ``self._gemini_down`` are skipped while their cooldown lasts.

        Error classes:
          429 / RESOURCE_EXHAUSTED -> park (key, model) 120s, continue
          401 / 403 (bad key)      -> park ALL models of that key 600s, next key
          404 model not found      -> drop the model from this attempt, next model
          network (curl != 0)      -> park (key, model) 300s, raise
          bad JSON                 -> last_err + continue

        Contract (unchanged): raise RuntimeError on failure, return str on
        success — ``_generate_text_with_fallback`` wraps this in a thread and
        falls back to templates on raise.
        """
        if not self.has_chat:
            raise RuntimeError(self._no_key_message())

        last_err: Optional[str] = None
        rate_limited = False

        for key in self.gemini_keys:
            # A dead key parks every (key, model) pair — skip the whole key fast.
            if all(
                time.monotonic() < self._gemini_down.get((key, m), 0.0)
                for m in self.gemini_models
            ):
                continue
            for model in self.gemini_models:
                if time.monotonic() < self._gemini_down.get((key, model), 0.0):
                    continue

                url = (
                    "https://generativelanguage.googleapis.com/v1beta"
                    f"/models/{model}:generateContent"
                )
                body_json = json.dumps(self._gemini_payload(prompt, temperature, max_tokens, top_p), ensure_ascii=False)

                try:
                    proc = subprocess.run(
                        [
                            "curl", "--ipv4", "--insecure", "-sS",
                            "-X", "POST", url,
                            "-H", f"x-goog-api-key: {key}",
                            "-H", "Content-Type: application/json",
                            "-d", body_json,
                            "--connect-timeout", "6",
                            "--max-time", str(self.gemini_timeout),
                        ],
                        capture_output=True,
                        text=True,
                        timeout=self.gemini_timeout + 2,
                    )
                except Exception as e:
                    self._gemini_mark_down(self._gemini_down, key, model, 300)
                    raise RuntimeError(f"Gemini connection failed: {type(e).__name__}: {e}")

                if proc.returncode != 0:
                    err = (proc.stderr or "").strip()[:200] or f"curl exit {proc.returncode}"
                    self._gemini_mark_down(self._gemini_down, key, model, 300)
                    raise RuntimeError(f"Gemini connection failed: {err}")

                try:
                    data = json.loads(proc.stdout or "{}")
                except Exception:
                    last_err = f"{model}: invalid JSON response: {(proc.stdout or '')[:160]}"
                    print(f"Gemini model {model} tra ve JSON khong hop le, thu model ke tiep...")
                    continue

                code, gstatus, message = self._gemini_extract_error(data)
                kind = self._gemini_classify(code, gstatus, message)

                if kind == "auth":
                    # Key-level failure: this key is dead for every model.
                    for m in self.gemini_models:
                        self._gemini_mark_down(self._gemini_down, key, m, 600)
                    last_err = f"key dead: HTTP {code} {message[:160]}"
                    print(f"Gemini key khong hop le (HTTP {code}) — bo qua toan bo model cua key nay.")
                    break  # next key

                if kind == "quota":
                    # Per-minute quota: park this pair only, keep rotating.
                    self._gemini_mark_down(self._gemini_down, key, model, 120)
                    rate_limited = True
                    last_err = f"{model}: HTTP 429 {message[:100]}"
                    print(f"Gemini {key[:6]}.../{model} bi rate-limit, thu model/tiep key ke...")
                    continue

                if kind == "notfound":
                    # Model does not exist for this project — drop it, keep the key.
                    last_err = f"{model}: HTTP 404 {message[:100]}"
                    print(f"Gemini model {model} khong ton tai (404), bo qua model nay...")
                    continue

                if code or gstatus or message:
                    last_err = f"{model}: HTTP {code} {message[:120]}"
                    print(f"Gemini model {model} loi HTTP {code}, thu model ke tiep...")
                    continue

                text = self._gemini_extract_text(data)
                if text:
                    return text
                last_err = f"{model}: empty text response"
                print(f"Gemini model {model} tra ve empty response, thu model ke tiep...")

        if rate_limited:
            raise RuntimeError(
                f"Gemini quota exhausted (429): {last_err or 'all keys/models rate-limited'}"
            )
        raise RuntimeError(f"Gemini generation failed: {last_err or 'no key/model available'}")

    def _chat_generate_stream(self, prompt: str, temperature=0.7, max_tokens=None, top_p=None):
        """Yield text chunks from Gemini ``:streamGenerateContent?alt=sse``.

        SSE shape: ``data: {"candidates":[{"content":{"parts":[{"text":"…"}]}}]}``
        — each part's text is yielded as one chunk (the caller's word-by-word
        pacing helper tolerates multi-word chunks).

        Same rotation/circuit rules as ``_chat_generate``: key-outer /
        model-inner, 429 parks a pair 120s, a dead key parks all of its pairs
        600s + moves on, 404 drops the model, network parks the pair 300s and
        raises so the caller falls back to the non-streaming cascade.
        Yields nothing when every key/model failed so the caller can fall back
        (contract unchanged: ``chat_with_rag_stream`` catches the raise).
        """
        if not self.has_chat:
            raise RuntimeError(self._no_key_message())

        last_err: Optional[str] = None

        for key in self.gemini_keys:
            if all(
                time.monotonic() < self._gemini_down.get((key, m), 0.0)
                for m in self.gemini_models
            ):
                continue
            for model in self.gemini_models:
                if time.monotonic() < self._gemini_down.get((key, model), 0.0):
                    continue

                url = (
                    "https://generativelanguage.googleapis.com/v1beta"
                    f"/models/{model}:streamGenerateContent?alt=sse"
                )
                body_json = json.dumps(self._gemini_payload(prompt, temperature, max_tokens, top_p), ensure_ascii=False)

                try:
                    proc = subprocess.Popen(
                        [
                            "curl", "--ipv4", "--insecure", "-sS", "-N",
                            "-X", "POST", url,
                            "-H", f"x-goog-api-key: {key}",
                            "-H", "Content-Type: application/json",
                            "-d", body_json,
                            "--connect-timeout", "6",
                            "--max-time", str(self.gemini_timeout),
                        ],
                        stdout=subprocess.PIPE,
                        stderr=subprocess.PIPE,
                        text=True,
                        bufsize=1,
                    )
                except Exception as e:
                    self._gemini_mark_down(self._gemini_down, key, model, 300)
                    raise RuntimeError(f"Gemini stream Popen failed: {type(e).__name__}: {e}")

                emitted = False
                stream_err: Optional[str] = None
                stream_kind: Optional[str] = None
                try:
                    for raw_line in proc.stdout:
                        line = raw_line.strip()
                        if not line or not line.startswith("data: "):
                            continue
                        data_str = line[6:].strip()
                        if data_str == "[DONE]":
                            break
                        try:
                            chunk = json.loads(data_str)
                        except json.JSONDecodeError:
                            continue
                        code, gstatus, message = self._gemini_extract_error(chunk)
                        if code or gstatus or message:
                            stream_kind = self._gemini_classify(code, gstatus, message)
                            if stream_kind == "auth":
                                for m in self.gemini_models:
                                    self._gemini_mark_down(self._gemini_down, key, m, 600)
                            elif stream_kind == "quota":
                                self._gemini_mark_down(self._gemini_down, key, model, 120)
                            stream_err = f"{model}: {stream_kind} HTTP {code} {message[:100]}"
                            break
                        text = self._gemini_extract_text(chunk, strip=False)
                        if text:
                            emitted = True
                            yield text
                finally:
                    try:
                        proc.kill()
                    except Exception:
                        pass

                if emitted:
                    return
                if stream_err:
                    last_err = stream_err
                    if stream_kind == "auth":
                        break  # whole key parked above — next key
                    print(f"Gemini stream {model} loi ({stream_err[:80]}), thu model ke tiep...")
                    continue
                last_err = f"{model}: empty stream response"
                print(f"Gemini stream {model} tra ve empty, thu model ke tiep...")

        raise RuntimeError(f"Gemini stream failed: {last_err or 'no key/model available'}")

    def _store_response_cache(self, cache_key: str, response: str) -> None:
        """Cache a successful LLM response with TTL + FIFO-LRU eviction.

        Mirrors _store_embed_cache: TTL (default 24h) first, then FIFO
        eviction when over capacity. 2048 entries × ~1KB avg ≈ 2MB RAM.
        """
        import time
        if not (response and isinstance(response, str)):
            return
        now = time.monotonic()

        if len(self._response_cache) >= self._response_cache_max:
            expired = [
                k for k, ts in self._response_cache_meta.items()
                if now - ts > self._response_cache_ttl
            ]
            for k in expired:
                self._response_cache.pop(k, None)
                self._response_cache_meta.pop(k, None)

            while len(self._response_cache) >= self._response_cache_max:
                oldest = next(iter(self._response_cache))
                self._response_cache.pop(oldest, None)
                self._response_cache_meta.pop(oldest, None)
        self._response_cache[cache_key] = response
        self._response_cache_meta[cache_key] = now

    def _generate_text_with_fallback(self, prompt: str, temperature=0.7, max_tokens=None, top_p=None) -> str:
        """Try the configured chat provider.

        The provider is called through curl --ipv4 --insecure for
        container compatibility.

        Returns the first successful text response. If every provider is
        missing or fails, raises RuntimeError so the caller can use a
        template fallback (never 502s).

        Results are cached for 24h (RESPONSE_CACHE_TTL_SECONDS) to avoid
        redundant API calls for identical prompts — e.g. the same career
        path or scholarship recommendation requested repeatedly.
        """
        import time as _time





        _cache_key = hashlib.md5(
            (prompt + f"|{temperature}|{max_tokens}|{top_p}").encode("utf-8")
        ).hexdigest()

        _cached = self._response_cache.get(_cache_key)
        if _cached is not None:
            _cached_ts = self._response_cache_meta.get(_cache_key, 0.0)
            if _time.monotonic() - _cached_ts <= self._response_cache_ttl:
                self._response_cache_hits += 1
                print(f"  [cache] Response cache HIT (prompt_hash={_cache_key[:8]}, "
                      f"ttl={int(self._response_cache_ttl)}s, hits={self._response_cache_hits})")
                return _cached
            else:

                self._response_cache.pop(_cache_key, None)
                self._response_cache_meta.pop(_cache_key, None)

        self._response_cache_misses += 1
        errors: dict = {}

        if self.has_chat:
            try:
                result = self._chat_generate(
                    prompt, temperature=temperature, max_tokens=max_tokens, top_p=top_p
                )
                if result:
                    self._store_response_cache(_cache_key, result)
                    print(f"  -> Gemini generate OK (model={self.chat_model_name})")
                    return result
            except Exception as e:
                errors["Gemini"] = str(e)
                print(f"Gemini generate failed: {e}")

        parts = []
        if not self.has_chat:
            parts.append("Gemini: không cấu hình")
        elif errors.get("Gemini"):
            parts.append(f"Gemini: {errors['Gemini'][:150]}")

        raise RuntimeError("Không thể sinh nội dung. " + "; ".join(parts))



    async def chat_with_rag(self, message: str, history: list = None, context: dict = None) -> dict:
        """
        Phương thức Chat RAG nâng cao với cơ chế chống ảo giác (Anti-Hallucination).
        Kết hợp dữ liệu từ ChromaDB, hệ thống.
        """






        cache_key = hashlib.md5(f"chat:{message}:{json.dumps(history or [])}:{json.dumps(context or {})}".encode()).hexdigest()
        cached_res = cache_service.get(cache_key)
        if cached_res:
            return cached_res

        history = history or []
        context = context or {}


        from services.vector_store import vector_store
        try:




            _rag_timeout = float(os.getenv("RAG_TIMEOUT_SECONDS", "8"))
            search_results = await asyncio.wait_for(
                asyncio.to_thread(
                    vector_store.query, message, n_results=None, hybrid=True
                ),
                timeout=_rag_timeout,
            )
            documents = search_results.get('documents', [[]])
            metadatas = search_results.get('metadatas', [[]])
            ids = search_results.get('ids', [[]])

            context_docs = documents[0] if documents and len(documents) > 0 else []
            meta_docs = metadatas[0] if metadatas and len(metadatas) > 0 else []
            id_docs = ids[0] if ids and len(ids) > 0 else []

            sources = []
            docs_str = ""
            if context_docs:
                for i, doc in enumerate(context_docs):
                    meta = meta_docs[i] if i < len(meta_docs) else {}
                    title = meta.get("title", f"Tài liệu tham khảo {i+1}")
                    doc_id = id_docs[i] if i < len(id_docs) else str(i)



                    doc_text = doc if len(doc) <= 1200 else doc[:1200] + "..."
                    docs_str += f"\n--- Tài liệu {i+1} ({title}) ---\n{doc_text}\n"

                    sources.append({
                        "doc_id": doc_id,
                        "title": title,
                        "snippet": doc[:200] + "..." if len(doc) > 200 else doc
                    })
            else:
                docs_str = "Không tìm thấy dữ liệu liên quan trong hệ thống kiến thức của EduMap."
        except Exception as e:
            print(f"Error querying vector store: {e}")



            docs_str = "Dữ liệu từ kho tri thức chưa sẵn sàng. Tôi sẽ trả lời dựa trên kiến thức chung."
            sources = []


        system_context_str = ""
        if context:
            system_context_str = "\nNGỮ CẢNH HỆ THỐNG THỜI GIAN THỰC:\n"
            for key, value in context.items():
                system_context_str += f"- {key}: {value}\n"


        system_instruction = f"""
        Bạn là Trợ lý ảo thông minh của EduMap DNTU (Trường Đại học Công nghệ Đồng Nai).

        DỮ LIỆU TỪ HỆ THỐNG RAG (Sự thật):
        {docs_str}
        {system_context_str}

        NGUYÊN TẮC HOẠT ĐỘNG (CORE RULES):
        1. ZERO HALLUCINATION: TUYỆT ĐỐI KHÔNG tự bịa ra thông tin không có trong phần DỮ LIỆU TỪ HỆ THỐNG RAG và NGỮ CẢNH HỆ THỐNG.
        2. Nếu câu hỏi không liên quan đến dữ liệu hệ thống, trả lời dựa trên kiến thuật chung nhưng phải khẳng định là thông tin tham khảo.
        3. Tư vấn nhiệt tình, chuyên nghiệp, sử dụng ngôn ngữ thân thiện với sinh viên.
        4. Trình bày rõ ràng, dùng dấu gạch đầu dòng "-" khi cần liệt kê.
        5. KHÔNG dùng markdown: không **, không *, không
        """


        history_str = ""
        for msg in history[-6:]:
            role = "Sinh viên" if msg.get("role") == "user" else "Trợ lý"
            history_str += f"{role}: {msg.get('content')}\n"

        prompt = f"{system_instruction}\n\nLỊCH SỬ TRÒ CHUYỆN:\n{history_str}\nSinh viên: {message}\nTrợ lý EduMap:"


        reply_text = None
        last_err = None

        if self.has_chat:
            try:
                response = await asyncio.to_thread(
                    self._chat_generate, prompt, max_tokens=2048, temperature=0.3, top_p=0.8
                )
                if response:
                    reply_text = response.strip()
            except Exception as e:
                last_err = str(e)
                print(f"Chat gen failed: {e}")

        if not reply_text:
            print(f"AI Generation Error: {last_err or 'no provider available'} — using template fallback")
            reply_text = self._chat_fallback_reply(message, sources, context)



        reply_text = _strip_markdown(reply_text)

        final_res = {"reply": reply_text, "sources": sources}
        cache_service.set(cache_key, final_res, ttl=3600)
        return final_res

    async def chat_with_rag_stream(self, message: str, history: list = None, context: dict = None):
        """True streaming RAG chat — yields SSE-formatted data strings.

        1. Lấy sources từ ChromaDB (giống chat_with_rag).
        2. Build prompt the same way.
         3. Gọi provider chat ở chế độ streaming để nhận từng token qua SSE.
         4. Nếu streaming không khả dụng, fallback sang non-streaming.

        Yield format: SSE data lines (``data: {json}\\n\\n``)
        - Metadata chunk (with sources) sent first
        - Token chunks
        - Done chunk
        """
        from services.vector_store import vector_store


        cache_key = hashlib.md5(f"chat_stream:{message}:{json.dumps(history or [])}:{json.dumps(context or {})}".encode()).hexdigest()
        cached_res = cache_service.get(cache_key)
        if cached_res:


            async for chunk in self._stream_word_by_word(
                cached_res.get('reply', ''), sources=cached_res.get('sources', []), is_final=True
            ):
                yield chunk
            return

        history = history or []
        context = context or {}
        sources = []
        docs_str = ""






        yield f"data: {json.dumps({'sources': [], 'meta': True, 'heartbeat': True})}\n\n"



        _stream_start = time.monotonic()

        try:
            _rag_timeout = float(os.getenv("RAG_TIMEOUT_SECONDS", "8"))
            search_results = await asyncio.wait_for(
                asyncio.to_thread(
                    vector_store.query, message, n_results=None, hybrid=True
                ),
                timeout=_rag_timeout,
            )
            documents = search_results.get('documents', [[]])
            metadatas = search_results.get('metadatas', [[]])
            ids = search_results.get('ids', [[]])

            context_docs = documents[0] if documents and len(documents) > 0 else []
            meta_docs = metadatas[0] if metadatas and len(metadatas) > 0 else []
            id_docs = ids[0] if ids and len(ids) > 0 else []

            if context_docs:
                for i, doc in enumerate(context_docs):
                    meta = meta_docs[i] if i < len(meta_docs) else {}
                    title = meta.get("title", f"Tài liệu tham khảo {i+1}")
                    doc_id = id_docs[i] if i < len(id_docs) else str(i)
                    doc_text = doc if len(doc) <= 1200 else doc[:1200] + "..."
                    docs_str += f"\n--- Tài liệu {i+1} ({title}) ---\n{doc_text}\n"
                    sources.append({"doc_id": doc_id, "title": title, "snippet": doc[:200] + "..." if len(doc) > 200 else doc})
            else:
                docs_str = "Không tìm thấy dữ liệu liên quan trong hệ thống kiến thức của EduMap."
        except Exception as e:
            print(f"Error querying vector store (stream): {e}")
            docs_str = "Dữ liệu từ kho tri thức chưa sẵn sàng. Tôi sẽ trả lời dựa trên kiến thức chung."
            sources = []


        system_context_str = ""
        if context:
            system_context_str = "\nNGỮ CẢNH HỆ THỐNG THỜI GIAN THỰC:\n"
            for key, value in context.items():
                system_context_str += f"- {key}: {value}\n"

        system_instruction = f"""
        Bạn là Trợ lý ảo thông minh của EduMap DNTU (Trường Đại học Công nghệ Đồng Nai).

        DỮ LIỆU TỪ HỆ THỐNG RAG (Sự thật):
        {docs_str}
        {system_context_str}

        NGUYÊN TẮC HOẠT ĐỘNG (CORE RULES):
        1. ZERO HALLUCINATION: TUYỆT ĐỐI KHÔNG tự bịa ra thông tin không có trong phần DỮ LIỆU TỪ HỆ THỐNG RAG và NGỮ CẢNH HỆ THỐNG.
        2. Nếu câu hỏi không liên quan đến dữ liệu hệ thống, trả lời dựa trên kiến thuật chung nhưng phải khẳng định là thông tin tham khảo.
        3. Tư vấn nhiệt tình, chuyên nghiệp, sử dụng ngôn ngữ thân thiện với sinh viên.
        4. Trình bày rõ ràng, dùng dấu gạch đầu dòng "-" khi cần liệt kê.
        5. KHÔNG dùng markdown: không **, không *, không
        """

        history_str = ""
        for msg in history[-6:]:
            role = "Sinh viên" if msg.get("role") == "user" else "Trợ lý"
            history_str += f"{role}: {msg.get('content', '')}\n"

        prompt = f"{system_instruction}\n\nLỊCH SỬ TRÒ CHUYỆN:\n{history_str}\nSinh viên: {message}\nTrợ lý EduMap:"


        yield f"data: {json.dumps({'sources': sources, 'meta': True})}\n\n"


        if self.has_chat:
            try:
                full_reply = ""
                for token in self._chat_generate_stream(
                    prompt, max_tokens=2048, temperature=0.3, top_p=0.8
                ):
                    full_reply += token
                    yield f"data: {json.dumps({'token': token, 'is_final': False})}\n\n"
                if full_reply:
                    yield f"data: {json.dumps({'done': True})}\n\n"
                    cache_service.set(
                        cache_key,
                        {"reply": _strip_markdown(full_reply), "sources": sources},
                        ttl=3600,
                    )
                    return
                print("Gemini streaming returned empty reply, falling back to non-streaming")
            except Exception as e:
                print(f"Gemini streaming failed, falling back to non-stream: {e}")

        if not self.is_ready:
            print("[stream] No LLM provider ready — using template fallback directly")




            reply_text = _strip_markdown(self._chat_fallback_reply(message, sources, context))
            async for chunk in self._stream_word_by_word(
                reply_text, sources=sources, is_final=True,
                max_duration=max(0.5, float(os.getenv("STREAM_PROXY_DEADLINE_SECONDS", "10"))
                                 - (time.monotonic() - _stream_start)),
            ):
                yield chunk
            cache_service.set(cache_key, {"reply": reply_text, "sources": sources}, ttl=3600)
            return







        _proxy_deadline = float(os.getenv("STREAM_PROXY_DEADLINE_SECONDS", "10"))
        _final_reserve = float(os.getenv("STREAM_FINAL_RESERVE_SECONDS", "1.5"))
        _elapsed = time.monotonic() - _stream_start
        _remaining_budget = max(1.5, _proxy_deadline - _elapsed - _final_reserve)
        _gen_budget = float(os.getenv("GEN_TIMEOUT_SECONDS", "8"))
        _gen_budget = min(_gen_budget, _remaining_budget)

        reply_text = None
        last_err = None

        if self.has_chat:
            _gen_elapsed = time.monotonic() - _stream_start
            if _gen_elapsed > _gen_budget:
                last_err = f"Timeout budget ({_gen_budget}s) exhausted after {_gen_elapsed:.1f}s"
                print(f"[stream] Generation budget exhausted — falling back to template: {last_err}")
            else:
                try:
                    response = await asyncio.wait_for(
                        asyncio.to_thread(
                            self._chat_generate, prompt,
                            max_tokens=2048, temperature=0.3, top_p=0.8,
                        ),
                        timeout=max(0.5, _gen_budget - _gen_elapsed),
                    )
                    if response:
                        reply_text = response.strip()
                except asyncio.TimeoutError:
                    last_err = f"Provider timeout after {_gen_budget - _gen_elapsed:.1f}s"
                    print(f"[stream] Provider timeout — falling back: {last_err}")
                except Exception as e:
                    last_err = str(e)
                    print(f"[stream] Chat provider failed — {type(e).__name__}: {str(e)[:200]}")

        if not reply_text:
            reply_text = self._chat_fallback_reply(message, sources, context)


        reply_text = _strip_markdown(reply_text)





        _stream_left = _proxy_deadline - (time.monotonic() - _stream_start)
        async for chunk in self._stream_word_by_word(
            reply_text, sources=sources, is_final=True,
            max_duration=max(0.5, _stream_left),
        ):
            yield chunk
        cache_service.set(cache_key, {"reply": reply_text, "sources": sources}, ttl=3600)

    async def _stream_word_by_word(self, text: str, sources: list = None,
                                   is_final: bool = False, delay: float = 0.03,
                                   max_duration: Optional[float] = None):
        """Yield a pre-computed reply as individual SSE chunks with a typing delay.

         Used when true streaming (any provider SSE) is unavailable
        reply is already in-memory, but we break it into word-level chunks so
        the frontend still shows a *typing effect* (chữ chạy) instead of dumping
        the whole answer at once.

        Parameters
        ----------
        text : str
            The full reply to stream.
        sources : list
            Source documents to send in the metadata chunk.
        is_final : bool
            If True, the last word chunk also carries ``is_final`` and ``done``.
        delay : float
            Seconds to sleep between word chunks (default 30 ms → ~readable but
            not painfully slow; tuned for 1 vCPU container).
        max_duration : float, optional
            Upper bound (seconds) for the whole stream. The per-word delay is
            shrunk so ``len(words) * delay <= max_duration``. Callers pass the
            time left before the NestJS proxy deadline (~10s) so long replies
            are delivered completely instead of being truncated mid-sentence.
        """
        import asyncio


        yield f"data: {json.dumps({'sources': sources or [], 'meta': True})}\n\n"


        import re
        words = re.split(r'( +|\n+)', text)
        words = [w for w in words if w]

        if max_duration is not None and words:

            delay = min(delay, max(0.0, max_duration) / len(words))

        for i, word in enumerate(words):
            yield f"data: {json.dumps({'token': word, 'is_final': False})}\n\n"
            await asyncio.sleep(delay)

        if is_final:
            yield f"data: {json.dumps({'done': True})}\n\n"

    def _chat_fallback_reply(self, message: str, sources: list, context: dict) -> str:
        """Fallback trả lời khi provider chat đều thất bại.
        Dựa trên dữ liệu RAG đã lấy được + context hệ thống để trả lời không cần LLM."""
        ctx = context or {}
        available_books = ctx.get("available_books", []) if isinstance(ctx.get("available_books"), list) else []
        educational_locations = ctx.get("educational_locations", []) if isinstance(ctx.get("educational_locations"), list) else []

        parts = []
        parts.append("Xin chào! Tôi là Trợ lý ảo của EduMap DNTU. Tôi đang sử dụng dữ liệu hệ thống để hỗ trợ bạn:")
        parts.append("")
        parts.append(f"**Câu hỏi của bạn:** {message}")
        parts.append("")
        if sources:
            parts.append("Dựa trên tài liệu tham khảo trong hệ thống:")
            for i, src in enumerate(sources, 1):
                title = src.get("title", f"Tài liệu {i}")
                snippet = src.get("snippet", "")
                if snippet and snippet.endswith("..."):
                    snippet = snippet[:-3]
                parts.append(f"  {i}. **{title}**: {snippet}")
            parts.append("")
        if available_books:
            parts.append(f"Sách liệu liên quan: {', '.join(str(b) for b in available_books[:5])}")
        if educational_locations:
            parts.append(f"Địa điểm giáo dục gần bạn: {educational_locations[0]}")
        parts.append("")
        parts.append("Lưu ý: Trả lời này dựa trên dữ liệu hệ thống EduMap. Để nhận tư vấn cá nhân hóa từ AI thực sự, vui lòng thử lại sau vài phút.")
        return "\n".join(parts)

    async def chat_response(self, message: str, history: list = None, context: dict = None):
        """Wrapper để tương thích với các module cũ."""
        res = await self.chat_with_rag(message, history, context)
        return res.get("reply")

    def _career_advice_fallback(self, user_info: dict, err: str = "") -> str:
        """SQLite-based career advice when all LLM providers are down.

        Reads real Vietnamese career_paths from the SQLite DB and matches
        by keyword overlap against the user's skills/interest. Never
        fabricates careers or organizations — returns honest empty-state
        text when the DB is empty or unreachable.

        AGENTS.md §6 data policy: only real Vietnamese data from
        ``scripts/real_vn_data.py``.
        """
        import sqlite3

        skills_raw = user_info.get("skills", "")
        if isinstance(skills_raw, str):
            skills = [s.strip() for s in skills_raw.split(",") if s.strip()]
        elif isinstance(skills_raw, list):
            skills = [str(s).strip() for s in skills_raw if s]
        else:
            skills = []

        interests_raw = user_info.get("interests", [])
        if isinstance(interests_raw, str):
            interests = [s.strip() for s in interests_raw.split(",") if s.strip()]
        elif isinstance(interests_raw, list):
            interests = [str(s).strip() for s in interests_raw if s]
        else:
            interests = []

        user_terms_lower = [str(s).lower().strip() for s in skills + interests if s]

        rows = self._read_fallback_rows(
            "SELECT title, field, description, skills_required, "
            "salary_range, demand_level FROM career_paths LIMIT 50",
            "SELECT title, field, description, "
            "CAST(skills_required AS TEXT) AS skills_required, "
            "salary_range, demand_level FROM career_paths LIMIT 50",
        )

        if not rows:
            return (
                f"Thông tin kỹ năng: {skills_raw}.\n"
                f"Hệ thống đang ở chế độ ngoại tuyến (SQLite trống hoặc không có API key)."
                 f" Để nhận tư vấn chi tiết từ AI, hãy cấu hình GEMINI_API_KEYS. Lỗi: {err[:140]}"
            )


        scored = []
        for row in rows:
            db_skills = []
            skills_field = row.get("skills_required")
            if skills_field:
                import json as _json
                try:
                    parsed = _json.loads(skills_field)
                    if isinstance(parsed, list):
                        db_skills = [str(s).lower().strip() for s in parsed]
                except Exception:
                    db_skills = [str(skills_field).lower().strip()]

            db_text = " ".join(db_skills + [
                str(row.get("title", "")),
                str(row.get("field", "")),
                str(row.get("description", "")),
            ]).lower()

            overlap = sum(1 for term in user_terms_lower if term and term in db_text)
            scored.append((row, overlap))

        scored.sort(key=lambda x: x[1], reverse=True)
        top = scored[:3]

        lines = [
            f"Lộ trình học tập (chế độ offline — SQLite careers match) dựa trên kỹ năng: {skills_raw or 'chưa cung cấp'}:",
            "",
        ]
        for row, score in top:
            salary = row.get("salary_range") or "Liên hệ nhà tuyển dụng"
            demand = row.get("demand_level") or "Chưa rảnh"
            lines.append(
                f"• {row.get('title', 'Không tên')}"
                f" | Lĩnh vực: {row.get('field', 'N/A')}"
                f" | Mức lương: {salary}"
                f" | Nhu cầu: {demand}"
                f" | Điểm khớp: {score}/{max(len(user_terms_lower), 1)}"
            )
            desc = (row.get("description") or "").strip()
            if desc:
                lines.append(f"  Mô tả: {desc[:200]}")
            lines.append("")

        lines.append(
            "Lưu ý: Đây là gợi ý từ SQLite dựa trên từ khóa. Để nhận Tư vấn AI chi "
            "tiết (Roadmap JSON, kỹ năng chi tiết, chiến lược phỏng vấn), hãy "
            "cấu hình GEMINI_API_KEYS."
        )
        return "\n".join(lines)

    async def generate_career_advice(self, user_info: dict):
        """Generate AI career advice.

         Primary:  the configured chat provider.
        Fallback: SQLite ``career_paths`` keyword matching against the user's
        skills — returns real Vietnamese career data with salary ranges and
        demand levels. This is a genuine data-driven recommendation, not a
        hardcoded template. AGENTS.md §6 data policy applies (real orgs only).
        """
        prompt = f"Tư vấn lộ trình học tập dựa trên kỳ năng: {user_info.get('skills')}"
        try:
            if not self.is_ready:
                raise RuntimeError("AI Service chưa sẵn sàng.")
            response = await asyncio.to_thread(self._generate_text_with_fallback, prompt, temperature=0.3)
            return response
        except Exception as e:
            print(f"Error in generate_career_advice: {e}")
            return self._career_advice_fallback(user_info, str(e))

    async def analyze_market_trends(self, market_data: list):
        """Phân tích xu hướng thị trường việc làm — LUÔN trả về kết quả thành công.

        Primary:  Adzuna API (dữ liệu việc làm thật, nếu có ADZUNA_APP_ID/KEY).
        Fallback: SQLite edumap.db (jobs, career_paths — luôn có sẵn trên Space).
         Được cấu hình bởi GEMINI_API_KEYS — không gọi LLM khi không có API.
        """

        keywords = []
        for item in market_data or []:
            if isinstance(item, dict):
                kw = item.get("keyword") or item.get("what") or item.get("query")
                if kw:
                    keywords.append(str(kw))
            elif isinstance(item, str):
                keywords.append(item)
        keyword = (keywords[0] if keywords else "AI")



        job_data = None
        if self.has_adzuna:
            job_data = await asyncio.to_thread(self._fetch_adzuna_jobs, keyword)


        if job_data is None:
            job_data = await asyncio.to_thread(self._get_local_trends, keyword)


        analysis = self._generate_trends_analysis(keyword, job_data)
        return {"status": "ok", "analysis": analysis}

    def _fetch_adzuna_jobs(self, keyword: str):
        """Fetch live job listings from Adzuna API via curl (--ipv4 --insecure).

        Uses curl with --ipv4 --insecure to bypass the Python ssl/urllib IPv6
        blackhole that causes hangs/timeouts on the host — the exact same
        pattern used by the providers in this file providers.
        Returns list of dicts or None on failure (falls back to local SQLite).
        """
        try:
            url = (
                f"https://api.adzuna.com/v1/api/jobs/"
                f"{self.adzuna_country}/search/1?"
                f"app_id={self.adzuna_app_id}&app_key={self.adzuna_app_key}"
                f"&results_per_page=10&what={urllib.parse.quote(keyword)}"
            )




            proc = subprocess.run(
                [
                    "curl", "--ipv4", "--insecure", "-sS", "-X", "GET",
                    "-H", "User-Agent: EduMap-AI/1.0",
                    "-H", "Accept: application/json",
                    "--connect-timeout", "6",
                    "--max-time", "15",
                    url,
                ],
                capture_output=True, text=True, timeout=20,
            )
            if proc.returncode != 0:
                err = (proc.stderr or "").strip()[:300] or f"curl exit {proc.returncode}"
                raise RuntimeError(f"Adzuna curl failed: {err}")
            if not (proc.stdout or "").strip():
                raise RuntimeError("Adzuna curl returned empty response (stdout empty)")
            data = json.loads(proc.stdout)
            results = data.get("results", [])
            print(f"  Adzuna API: fetched {len(results)} jobs for '{keyword}'")
            return [
                {
                    "title": r.get("title", ""),
                    "company": (r.get("company") or {}).get("display_name", ""),
                    "location": (r.get("location") or {}).get("display_name", ""),
                    "category": (r.get("category") or {}).get("label", ""),
                    "salary": r.get("salary_min") or r.get("salary_max") or "N/A",
                }
                for r in results
            ]
        except Exception as e:
            print(f"  Adzuna API failed ({type(e).__name__}): {e} — falling back to local SQLite")
            return None

    def _get_local_trends(self, keyword: str) -> list:
        """Read real job market rows for the trend report.

        Production reads Postgres (``jobs`` + ``career_paths``); the bundled
        SQLite file is only used when ``DB_TYPE=sqlite``. An unreachable
        database yields an empty list, which the template report renders as
        "no market data" instead of inventing sample postings.
        """
        results = []
        job_rows = self._read_fallback_rows(
            "SELECT title, company_name, location, job_type, salary_range, required_skills "
            "FROM jobs WHERE status = 'active' LIMIT 10",
            "SELECT title, company_name, location, CAST(job_type AS TEXT) AS job_type, "
            "salary_range, CAST(required_skills AS TEXT) AS required_skills "
            "FROM jobs WHERE status = 'active' LIMIT 10",
        )
        for row in job_rows:
            skills_raw = row.get("required_skills") or "[]"
            try:
                skills = json.loads(skills_raw) if isinstance(skills_raw, str) else skills_raw
            except Exception:
                skills = [str(skills_raw)]
            results.append({
                "title": row.get("title"), "company": row.get("company_name"),
                "location": row.get("location"), "category": row.get("job_type"),
                "salary": row.get("salary_range"), "skills": skills,
            })

        path_rows = self._read_fallback_rows(
            "SELECT title, field, description FROM career_paths LIMIT 10",
            "SELECT title, field, description FROM career_paths LIMIT 10",
        )
        for row in path_rows:
            results.append({
                "title": row.get("title"), "company": row.get("field"), "location": "",
                "category": "career_path", "salary": "", "skills": "",
                "description": row.get("description"),
            })

        print(f"  Local DB: fetched {len(results)} records for '{keyword}'")
        return results

    def _generate_trends_analysis(self, keyword: str, market_data: list) -> str:
        """Build a template-based market trends report from structured data (no LLM)."""
        from collections import Counter

        if not market_data:
            return (
                f"Phân tích xu hướng thị trường việc làm '{keyword}':\n"
                f"- Hiện tại không có dữ liệu thị trường khả dụng.\n"
                f"- Khuyến nghị: Cấu hình ADZUNA_APP_ID + ADZUNA_APP_KEY để kết nối API Adzuna, "
                f"hoặc để crawler việc làm ghi thêm dữ liệu vào bảng jobs."
            )

        skills = []
        for d in market_data:
            s = d.get("skills", "")
            if isinstance(s, list):
                skills.extend(s)
            elif s:
                skills.append(s)
        top_skills = Counter(skills).most_common(5)
        top_cats = Counter(d.get("category", "") for d in market_data if d.get("category")).most_common(5)
        top_locs = Counter(d.get("location", "") for d in market_data if d.get("location")).most_common(3)

        lines = [
            f"📊 BÁO CÁO XU HƯỚNG THỊ TRƯỜNG — '{keyword}'",
            "",
            f"🔍 Tổng quan: Phân tích dựa trên {len(market_data)} mẫu tin thị trường việc làm.",
            "",
            "📌 Kỹ năng nổi bật:",
        ]
        for sk, cnt in top_skills:
            lines.append(f"  • {sk}: {cnt} lần xuất hiện")
        if not top_skills:
            lines.append("  • Chưa có dữ liệu kỹ năng chi tiết.")
        lines.append("")
        lines.append("📌 Phân khúc ngành/nghề:")
        for cat, cnt in top_cats:
            lines.append(f"  • {cat}: {cnt} vị trí")
        lines.append("")
        lines.append("📌 Khu vực tập trung:")
        for loc, cnt in top_locs:
            lines.append(f"  • {loc}: {cnt} vị trí")
        lines.append("")
        lines.append("📌 Dự báo: Thị trường việc làm liên quan đến "
                      f"'{keyword}' đang phát triển mạnh, đặc biệt trong "
                      "lĩnh vực công nghệ thông tin và kỹ năng số. Các "
                      "doanh nghiệp tại TP. HCM, Hà Nội và Đồng Nai đang tìm "
                      "kiếm ứng viên với kết hợp kỹ năng kỹ thuật + mềm. "
                      f"Người học nên tập trung phát triển lộ trình học tập "
                      f"liên quan đến '{keyword}' để đáp ứng nhu cầu thị trường.")
        return "\n".join(lines)

    async def generate_daily_insight(self, dashboard_data: dict) -> dict:
        if not self.is_ready:
            return self._daily_insight_fallback(dashboard_data or {})

        dashboard_data = dashboard_data or {}
        prompt = f"Dựa trên dữ liệu dashboard: {json.dumps(dashboard_data)}, hãy đưa ra 1 lời khuyên ngắn gọn."



        providers = []
        if self.has_chat:
            providers.append((self._chat_generate, "Gemini"))
        for gen_fn, label in providers:
            try:
                response = await asyncio.to_thread(gen_fn, prompt)
                if response:
                    return {"insight": response}
            except Exception as e:
                print(f"{label} daily_insight failed: {e}")
        return self._daily_insight_fallback(dashboard_data)

    def _daily_insight_fallback(self, dashboard_data: dict) -> dict:
        """Sinh insight mẫu từ dữ liệu dashboard, không cần gọi LLM."""
        stats = (dashboard_data or {}).get("stats", {}) or {}
        learning = stats.get("learning_materials", 0)
        skills = stats.get("skills_mastered", 0)
        community = stats.get("community_contributions", 0)
        certs = stats.get("certificates_earned", 0)
        upcoming = (dashboard_data or {}).get("upcoming_mentoring", []) or []

        parts = []
        if learning:
            parts.append(f"Bạn đã tích lũy {learning} tài liệu học liệu.")
        if skills:
            parts.append(f"Đã ch conquistar {skills} kỹ năng.")
        if certs:
            parts.append(f"Có {certs} chứng chỉ đã đạt.")
        if upcoming:
            parts.append(f"Có {len(upcoming)} lịch mentoring sắp tới.")

        if not parts:
            message = "Hãy bắt đầu bằng cách lưu tài liệu hoặc đăng ký sự kiện trên EduMap."
            action = "Khám phá thư viện hoặc bản đồ địa điểm học tập gần bạn."
        else:
            message = " ".join(parts) + " Hãy duy trì thói quen học tập thường xuyên."
            action = "Xem lại mục Hoạt động của tôi để theo dõi tiến độ."

        return {
            "motivation_message": message,
            "suggested_action": action,
        }



    def _extract_json(self, text: str):
        """
        Bóc tách JSON (Mảng hoặc Đối tượng) từ văn bản trả về của AI một cách an toàn bằng Regex.
        Hỗ trợ loại bỏ các ký tự thừa, markdown blocks.
        """
        if not text:
            return None

        try:
            import json
            import re


            json_match = re.search(r'```json\s*([\s\S]*?)\s*```', text)
            if json_match:
                try:
                    return json.loads(json_match.group(1).strip())
                except:
                    pass


            text_cleaned = text.strip()


            start_obj = text_cleaned.find('{')
            start_arr = text_cleaned.find('[')

            start = -1
            if start_obj != -1 and (start_arr == -1 or start_obj < start_arr):
                start = start_obj
                end = text_cleaned.rfind('}') + 1
            elif start_arr != -1:
                start = start_arr
                end = text_cleaned.rfind(']') + 1

            if start != -1:
                candidate = text_cleaned[start:end]

                candidate = re.sub(r',\s*([\]}])', r'\1', candidate)
                return json.loads(candidate)

            return None
        except Exception as e:
            print(f"Error extracting JSON: {e}")
            return None

    async def recommend_career(self, data: CareerAnalysisRequest) -> list:
        """Recommend careers. Falls back to a template list when all providers are down."""
        try:

            cache_key = hashlib.md5(f"career:{hashlib.md5(data.json().encode()).hexdigest()}".encode()).hexdigest()
            cached_res = cache_service.get(cache_key)
            if cached_res:
                return cached_res

            if not self.is_ready:
                raise RuntimeError("AI Service chưa sẵn sàng.")

            prompt = f"""
            Phân tích hồ sơ sinh viên: {data.json()}
            Đề xuất 3 nghề nghiệp phù hợp nhất tại Việt Nam.
            Đối với mỗi nghề nghiệp, cung cấp điểm đánh giá (0-100) cho biểu đồ Radar trên 5 tiêu chí:
            - Technical (Kỹ thuật)
            - Soft Skills (Kỹ năng mềm)
            - Problem Solving (Giải quyết vấn đề)
            - Language (Ngoại ngữ)
            - Creativity (Sáng tạo)

            Trả về mảng JSON gồm: title, match_score, explanation, missing_skills, radar_chart: {{criteria: score}}
            Chỉ trả về JSON.
            """
            response = await asyncio.to_thread(self._generate_text_with_fallback, prompt, temperature=0.3, max_tokens=1024, top_p=0.8)
            result = self._extract_json(response)

            if result and isinstance(result, list):
                cache_service.set(cache_key, result, ttl=86400)

            if result is None or not isinstance(result, list):
                raise RuntimeError("AI trả về JSON không hợp lệ cho recommend_career.")
            return result
        except Exception as e:
            print(f"Error in recommend_career: {e}")
            return self._recommend_career_fallback(data, str(e))

    async def recommend_career_semantic(self, skills: List[str], interests: List[str] = None,
                                         experience_level: str = "beginner", user_id: str = None) -> list:
        """Semantic-vector career recommendation via ChromaDB.

        Thay thế if-else keyword matching trong career.service.ts bằng cosine-similarity
        search trong ChromaDB. Flow:
          1. Kết hợp skills + interests thành query text → embed → tìm top-N career paths
             trong ChromaDB (các career_paths đã được seed bởi seed_vector_db.py).
          2. Nếu LLM khả dụng, dùng LLM enrich mỗi kết quả với explanation + radar_chart.
          3. Nếu LLM không khả dụng, dùng semantic results trực tiếp (graceful degradation).

        Luôn trả về danh sách có cấu trúc: title, match_score, explanation, missing_skills,
        radar_chart — khớp với backend career suggestCareer() output format.
        """
        interests = interests or []
        from services.vector_store import vector_store


        all_input = list(skills) + list(interests)
        semantic_results = await asyncio.to_thread(
            vector_store.semantic_career_search, all_input, 5
        ) if vector_store else []


        cache_key = hashlib.md5(f"career_semantic:{hashlib.md5(','.join(sorted(all_input)).encode()).hexdigest()}".encode()).hexdigest()
        cached = cache_service.get(cache_key)
        if cached and isinstance(cached, list):
            return cached

        if not semantic_results:

            return self._recommend_career_fallback(
                type("Req", (), {"skills": all_input, "full_name": "", "mbti_type": None,
                                  "career_aspirations": interests, "recent_keywords": None,
                                  "holland_code": None, "user_id": user_id or "unknown",
                                  "json": lambda self: json.dumps({"skills": self.skills,
                                                                   "career_aspirations": self.career_aspirations})})(),
                "No semantic results from ChromaDB"
            )


        enriched = []
        if self.is_ready:
            enrichment_prompt = f"""
            Bạn là chuyên gia tư vấn nghề nghiệp. Dưới đây là {len(semantic_results)} gợi ý nghề nghiệp từ semantic search:
            {json.dumps(semantic_results, ensure_ascii=False)}

            Hồ sơ sinh viên:
            - Kỹ năng: {', '.join(skills) if skills else 'Chưa có'}
            - Sở thích: {', '.join(interests) if interests else 'Chưa có'}
            - Trình độ: {experience_level}

            Hãy tạo explanation ngắn gọn (1-2 câu) cho mỗi nghề nghiệp và thêm radar_chart cho 5 tiêu chí:
            Technical, Soft Skills, Problem Solving, Language, Creativity.
            Chỉ trả về JSON: [{{title, match_score, explanation, missing_skills, radar_chart: {{criteria: score}}}}]
            Giữ nguyên match_score từ semantic results. Chỉ trả về JSON, không giải thích thêm.
            """
            try:
                response = await asyncio.to_thread(
                    self._generate_text_with_fallback, enrichment_prompt,
                    temperature=0.3, max_tokens=2048, top_p=0.8
                )
                result = self._extract_json(response)
                if result and isinstance(result, list) and len(result) > 0:
                    enriched = result
            except Exception as e:
                print(f"Semantic career enrichment failed: {e}")


        if not enriched:
            for item in semantic_results:
                missing = item.get('missing_skills', [])
                enriched.append({
                    "title": item.get('title', ''),
                    "match_score": item.get('match_score', 0),
                    "explanation": f"Phù hợp với {len(item.get('matched_skills', []))} kỹ năng đã có. "
                                   f"Lĩnh vực: {item.get('field', 'Không xác định')}. "
                                   f"Bạn cần bổ sung: {', '.join(missing[:3]) if missing else 'không có'}."
                                   if missing else
                                   f"Phù hợp với {len(item.get('matched_skills', []))} kỹ năng. "
                                   f"Lĩnh vực: {item.get('field', 'Không xác định')}.",
                    "missing_skills": missing,
                    "demand_level": "Cao",
                    "radar_chart": {
                        "Technical": item.get('match_score', 70),
                        "Soft Skills": 70,
                        "Problem Solving": 70,
                        "Language": 65,
                        "Creativity": 72,
                    },
                })

        if enriched:
            cache_service.set(cache_key, enriched, ttl=86400)

        return enriched

    async def generate_learning_path(self, data: LearningPathRequest) -> dict:
        """
        Tạo lộ trình học tập cá nhân hóa dựa trên trình độ và mục tiêu nghề nghiệp.
        Khi mọi provider AI đều thất bại, trả về lộ trình mẫu thay thế.
        """
        try:

            cache_key = hashlib.md5(f"path:{data.user_id}:{data.target_role}:{data.current_level}".encode()).hexdigest()
            cached_res = cache_service.get(cache_key)
            if cached_res:
                return cached_res

            if not self.is_ready:
                raise RuntimeError("AI Service chưa sẵn sàng.")

            prompt = f"""
            Xây dựng lộ trình học tập chi tiết cho sinh viên:
            - Mục tiêu: {data.target_role}
            - Trình độ hiện tại: {data.current_level}
            - Thời gian cam kết: {data.time_commitment_hours_per_week} giờ/tuần

            Yêu cầu:
            1. Phân rã thành các bước (steps) cụ thể.
            2. Mỗi bước bao gồm: step_number, title, estimated_weeks, description (tiếng Việt).
            3. Tính toán total_estimated_months dựa trên tổng số tuần.
            4. Trả về định dạng JSON: {{target_role, total_estimated_months, steps: []}}

            Chỉ trả về JSON.
            """
            response = await asyncio.to_thread(self._generate_text_with_fallback, prompt, temperature=0.3, max_tokens=2048, top_p=0.8)
            result = self._extract_json(response)

            if result:
                cache_service.set(cache_key, result, ttl=86400)

            if result is None:
                raise RuntimeError("AI trả về JSON không hợp lệ cho generate_learning_path.")
            return result
        except Exception as e:
            print(f"Error in generate_learning_path: {e}")
            return self._learning_path_fallback(data, str(e))

    async def analyze_geo_density(self, data: GeoDensityAnalysisRequest, hubs: list = None, stats: dict = None) -> dict:
        """Analyze education density. Falls back to a template analysis when all providers are down."""
        hubs = hubs or []
        try:
            if not self.is_ready:
                raise RuntimeError("AI Service chưa sẵn sàng.")
            stats = stats or {}
            by_category = stats.get("by_category") or {}
            point_count = stats.get("total", len(getattr(data, "points", []) or []))
            prompt = f"""
            Phân tích mật độ giáo dục tại {data.city}. CHỈ được dùng đúng các số liệu sau:
            - Tổng số địa điểm trong dữ liệu: {point_count}
            - Phân bố theo loại: {json.dumps(by_category, ensure_ascii=False)}
            - Diện tích vùng dữ liệu: {stats.get('area_km2')} km²
            - Mật độ: {stats.get('density_per_km2')} địa điểm/km²
            - Các cụm giáo dục (Hubs) phát hiện được: {json.dumps(hubs, ensure_ascii=False, default=str)}

            QUY TẮC BẮT BUỘC:
            - Không suy đoán, không bịa thêm số liệu, tên trường, tên địa phương hay thống kê ngoài dữ liệu trên.
            - Nếu dữ liệu còn mỏng, phải nói rõ "dữ liệu còn mỏng" thay vì đưa kết luận chắc chắn.
            - Mỗi nhận xét phải gắn với một số liệu có trong dữ liệu.

            Hãy đưa ra:
            1. Nhận xét về sự phân bổ.
            2. Đánh giá mức độ thuận tiện cho sinh viên.
            3. Đề xuất khu vực cần đầu tư thêm (chỉ dựa trên dữ liệu đã cho).

            Trả về JSON: {{summary, density_score, recommendations: []}}
            """
            response = await asyncio.to_thread(self._generate_text_with_fallback, prompt, temperature=0.2, max_tokens=1024, top_p=0.8)
            result = self._extract_json(response)
            if result is None:
                raise RuntimeError("AI trả về JSON không hợp lệ cho analyze_geo_density.")
            if not result.get("density_score"):
                result["density_score"] = stats.get("density_per_km2")
            return result
        except Exception as e:
            print(f"Error in analyze_geo_density: {e}")
            return self._geo_analysis_fallback(data, hubs, str(e), stats)

    async def summarize_material(self, data: MaterialSummaryRequest) -> dict:
        """Summarize learning material. Falls back to a template summary when all providers are down."""
        try:
            if not self.is_ready:
                raise RuntimeError("AI Service chưa sẵn sàng.")
            prompt = f"Tóm tắt tài liệu: {data.title}. Trả về JSON: {{summary, key_concepts: []}}"
            response = await asyncio.to_thread(self._generate_text_with_fallback, prompt, temperature=0.3, max_tokens=512)
            result = self._extract_json(response)
            if result is None:
                raise RuntimeError("AI trả về JSON không hợp lệ cho summarize_material.")
            return result
        except Exception as e:
            print(f"Error in summarize_material: {e}")
            return self._summarize_material_fallback(data, str(e))

    async def explain_learning_space_recommendation(self, spot: dict, preferences: dict) -> dict:
        """Generate a human-readable explanation of why a learning spot was
        recommended, given its attributes and the user's search preferences.

        Caches results for 24h (TTL=86400s) keyed on spot_id + a hash of the
        preferences, so repeated requests for the same spot don't re-hit the LLM.
        Falls back to a static template when all providers are down.
        """
        try:

            cache_key = hashlib.md5(
                f"ls_explain:{spot.get('id', '')}:{hashlib.md5(json.dumps(preferences, sort_keys=True, default=str).encode()).hexdigest()}"
                .encode()
            ).hexdigest()
            cached = cache_service.get(cache_key)
            if cached and isinstance(cached, dict) and cached.get("explanation"):
                return cached

            if not self.is_ready:
                raise RuntimeError("AI Service chưa sẵn sàng.")


            spot_name = spot.get("name", "địa điểm")
            spot_type = spot.get("type", "")
            rating = spot.get("rating_avg", 0)
            quietness = spot.get("quietness", "")
            has_wifi = spot.get("has_wifi", False)
            amenities = spot.get("amenities", [])
            distance = spot.get("distance_km", "?")
            open_now = spot.get("open_now", False)
            criteria = spot.get("matching_criteria", {})

            def _fmt(v, scale: float = 1):
                try:
                    return round(float(v) * scale, 1)
                except (TypeError, ValueError):
                    return "không rõ"

            prompt = (
                f"Giải thích ngắn gọn (1-2 câu, tiếng Việt) tại sao địa điểm "
                f"'{spot_name}' (loại: {spot_type}) được đề xuất cho người dùng "
                f"đang tìm nơi học gần đây. Thông tin: cách {distance} km, "
                f"đánh giá {rating}/5, yên tĩnh {quietness}/5, wifi: "
                f"{'có' if has_wifi else 'không'}, tiện ích: "
                f"{', '.join(amenities) if amenities else 'không rõ'}, "
                f"đang mở: {'có' if open_now else 'không'}. "
                f"Điểm số tiêu chí: khoảng cách {_fmt(criteria.get('distance'))}, "
                f"đánh giá {_fmt(criteria.get('rating'))}, wifi {_fmt(criteria.get('wifi'))}, "
                f"yên tĩnh {_fmt(criteria.get('quietness'))}, mở cửa {_fmt(criteria.get('open_now'))}. "
                f"Người dùng ưu tiên: {json.dumps(preferences, default=str, ensure_ascii=False)}. "
                f"QUY TẮC: chỉ diễn đạt lại đúng các thuộc tính trên, không thêm địa chỉ, "
                f"tiện ích, số liệu hay chi tiết nào không có trong dữ liệu; "
                f"nếu thiếu thông tin thì nói là chưa có dữ liệu. "
                f"Trả về JSON: {{explanation: \"...\"}}"
            )

            response = await asyncio.to_thread(
                self._generate_text_with_fallback, prompt,
                temperature=0.4, max_tokens=300,
            )
            result = self._extract_json(response)
            if result is None or not result.get("explanation"):
                raise RuntimeError("AI trả về JSON không hợp lệ cho learning_space_explain.")

            out = {
                "explanation": str(result["explanation"]),
                "degraded": False,
                "reason": None,
            }
            cache_service.set(cache_key, out, ttl=86400)
            return out
        except Exception as e:
            print(f"Error in explain_learning_space_recommendation: {e}")
            return self._explain_learning_space_fallback(spot, preferences, str(e))

    def _explain_learning_space_fallback(self, spot: dict, preferences: dict, err: str = "") -> dict:
        """Template-based explanation when all LLM providers are down."""
        name = spot.get("name", "địa điệm")
        rating = spot.get("rating_avg", 0)
        quietness = spot.get("quietness", "")
        has_wifi = spot.get("has_wifi", False)
        distance = spot.get("distance_km", "?")
        criteria = spot.get("matching_criteria", {}) or {}

        reasons = []
        if criteria.get("distance", 0) >= 0.7:
            reasons.append(f"gần bạn ({distance} km)")
        if criteria.get("rating", 0) >= 0.7:
            reasons.append(f"đánh giá cao ({rating}/5)")
        if criteria.get("quietness", 0) >= 0.7:
            reasons.append(f"không gian yên tĩnh (độ yên tĩnh {quietness}/5)")
        if has_wifi:
            reasons.append("có Wi-Fi")
        if criteria.get("open_now", 0) >= 0.7:
            reasons.append("hiện đang mở cửa")
        if not reasons:
            reasons.append("phù hợp với tiêu chí tìm kiếm của bạn")

        explanation = (
            f"{name} được đề xuất vì: {', '.join(reasons)}. "
            f"(Giải thích tự động khi AI không khả dụng.)"
        )
        return {
            "explanation": explanation,
            "degraded": True,
            "_degraded": True,
            "reason": f"AI unavailable -- template fallback ({err[:150]})",
        }

    async def match_mentors(self, data: "MatchRequest") -> list:
        """Match mentors for a student. Falls back to an empty list when all providers are down.

        Safety-net cap: ngay cả khi backend đã pre-filter, chúng ta vẫn giới hạn
        số mentor trong prompt bằng ``data.max_mentors`` (mặc định 15) để đảm bảo
        không có trường hợp nào gây tràn token khi số lượng mentor rất lớn.
        """
        try:
            if not self.is_ready:
                raise RuntimeError("AI Service chưa sẵn sàng.")



            max_mentors = getattr(data, "max_mentors", 15)
            mentors = data.available_mentors[:max_mentors] if data.available_mentors else []


            mentors_json = json.dumps(
                [m.model_dump(mode="json") for m in mentors],
                ensure_ascii=False,
            )

            student_specialty = getattr(data, "student_specialty", None)
            student_region = getattr(data, "student_region", None)

            pre_filter_info = ""
            if student_specialty or student_region:
                parts = []
                if student_specialty:
                    parts.append(f"Chuyên ngành: {student_specialty}")
                if student_region:
                    parts.append(f"Khu vực: {student_region}")
                pre_filter_info = f" (Đã lọc trước theo: {', '.join(parts)})"

            prompt = f"""Ghép nối mentor cho sinh viên{pre_filter_info}

Sinh viên:
- Kỹ năng cần: {json.dumps(data.student_skills_needed, ensure_ascii=False)}
- MBTI: {data.student_mbti}
- Ngày rảnh: {json.dumps(data.preferred_days, ensure_ascii=False)}

Danh sách mentor đã được pre-filter (tối đa {max_mentors}):
{mentors_json}

Trả về mảng JSON: [{{mentor_id, name, match_score, match_reasons: []}}]"""

            response = await asyncio.to_thread(self._generate_text_with_fallback, prompt, temperature=0.3, max_tokens=1024, top_p=0.8)
            result = self._extract_json(response)
            if result is None or not isinstance(result, list):
                raise RuntimeError("AI trả về JSON không hợp lệ cho match_mentors.")
            return result
        except Exception as e:
            print(f"Error in match_mentors: {e}")
            return self._match_mentors_fallback(data, str(e))


    async def rank_impact_matches(self, data: "ImpactMatchRequest") -> dict:
        """Rank need↔sponsor pairs by match quality. Falls back gracefully
        when all LLM providers are down.

        Mirrors ``match_mentors``: the backend has already pre-filtered at
        the SQLite layer (cost / location / category, LIMIT 15). We still
        enforce a hard cap via ``max_results`` to guarantee no token overflow.

        Returns a dict (not a list) so the router can detect the ``degraded``
        + ``reason`` flags for graceful-degradation signalling.
        """
        try:
            if not self.is_ready:
                raise RuntimeError(
                    "AI Service chưa sẵn sàng. Cấu hình GEMINI_API_KEYS."
                )

            max_results = getattr(data, "max_results", 15) or 15
            max_results = max(1, min(max_results, 30))
            pairs = (data.pairs or [])[:max_results]


            pairs_json = json.dumps(
                [p.model_dump(mode="json") for p in pairs],
                ensure_ascii=False,
            )

            region = getattr(data, "region", None)
            category = getattr(data, "category", None)
            pre_filter_parts = []
            if region:
                pre_filter_parts.append(f"Khu vực: {region}")
            if category:
                pre_filter_parts.append(f"Danh mục: {category}")
            pre_filter_info = ""
            if pre_filter_parts:
                pre_filter_info = f" (Đã lọc trước: {', '.join(pre_filter_parts)})"

            prompt = f"""Bạn là chuyên gia ghép nối nguồn lực đến nơi cần cho lĩnh vực giáo dục tại Việt Nam.{pre_filter_info}

Nhiệm vụ: Xếp hạng các cặp (nhu cầu ↔ nhà tài trợ) dưới đây theo mức độ phù hợp.
Các yếu tố cần xem xét:
1. **Chi phí**: nhà tài trợ có ngân sách đủ trả cho nhu cầu không? (budget_amount >= cost_estimate)
2. **Lĩnh vực**: nhà tài trợ có focus_areas phù hợp với category/tags của nhu cầu không?
3. **Khu vực**: nhà tài trợ và nhu cầu có cùng khu vực (location) không?
4. **Khẩn cấp**: nhu cầu cấp bậc urgency cao nên được ưu tiên.
5. **Độ tin cậy**: nhà tài trợ is_verified hay không (ưu tiên verified).

Danh sách cặp đã pre-filter (tối đa {max_results}):
{pairs_json}

Trả về **mảng JSON** sau:
[{{need_id, sponsor_id, match_score (0-100), match_reasons: [string], next_steps: [string]}}]

- match_score: số thực 0-100, càng cao càng phù hợp.
- match_reasons: 2-3 lý do ngắn gọn tại sao cặp này phù hợp.
- next_steps: 1-2 bước tiếp theo đề xuất (ví dụ: "Liên hệ sponsor qua email", "Gửi đề xuất chi tiết").
- Sắp xếp theo match_score giảm dần.
- Nếu không có cặp nào phù hợp, trả về mảng rỗng []."""

            response = await asyncio.to_thread(
                self._generate_text_with_fallback,
                prompt,
                temperature=0.3,
                max_tokens=2048,
                top_p=0.8,
            )
            result = self._extract_json(response)
            if result is None or not isinstance(result, list):
                raise RuntimeError("AI trả về JSON không hợp lệ cho rank_impact_matches.")


            clean = []
            for m in result:
                if isinstance(m, dict):
                    clean.append({
                        "need_id": m.get("need_id", ""),
                        "sponsor_id": m.get("sponsor_id", ""),
                        "match_score": float(m.get("match_score", 0)),
                        "match_reasons": m.get("match_reasons", []) or [],
                        "next_steps": m.get("next_steps", []) or [],
                    })
            return {"ranked_matches": clean, "degraded": False, "reason": None}
        except Exception as e:
            print(f"Error in rank_impact_matches: {e}")
            return self._impact_match_fallback(data, str(e))


    def _impact_match_fallback(self, data: "ImpactMatchRequest", err: str = "") -> dict:
        """Graceful-degradation fallback when all LLM providers are down.

        Returns a dict with an empty ``ranked_matches`` list and
        ``degraded=True`` so the router (and ultimately the frontend) can
        surface a helpful message instead of a 502 that blocks the feature.
        """
        reason = f"AI unavailable -- graceful degradation ({err[:140]})"


        pairs = (data.pairs or [])[:15]
        template_matches = []
        for p in pairs:
            budget = float(p.sponsor.budget_amount)
            cost = float(p.need.cost_estimate)
            cost_fit = min(100, (budget / cost * 50) + 50) if cost > 0 else 50
            cat_ok = 1 if getattr(p, "category_match", False) else 0
            score = round(cost_fit * 0.7 + cat_ok * 30, 1)
            template_matches.append({
                "need_id": p.need_id,
                "sponsor_id": p.sponsor_id,
                "match_score": score,
                "match_reasons": [
                    f"Dựa trên phù hợp ngân sách (template): sponsor có ngân sách {budget:,.0f} cho nhu cầu {cost:,.0f}.",
                ],
                "next_steps": ["Liên hệ sponsor qua email/website để thảo luận chi tiết."],
            })
        template_matches.sort(key=lambda x: x["match_score"], reverse=True)
        return {
            "ranked_matches": template_matches,
            "degraded": True,
            "reason": reason,
        }


    async def rank_resource_matches(self, data: "ResourceExchangeRequest") -> dict:
        """Rank resource↔request pairs and build a greedy transport schedule.
        Falls back gracefully when all LLM providers are down.

        Mirrors ``rank_impact_matches``: the backend has already pre-filtered at
        the SQLite layer (type/condition/location, LIMIT 15) and produced a
        SQLite-side score per pair. We still enforce a hard cap via
        ``max_results`` to guarantee no token overflow, then ask the LLM to:

          1. Re-rank pairs by semantic fit (0–100).
          2. Explain WHY each resource matches the request.
          3. Suggest next steps (contact, pickup).

        The greedy transport schedule is computed in Python (not the LLM) so
        it is deterministic and conflict-free — see ``_build_transport_schedule``.

        Returns a dict so the router can detect ``degraded`` + ``reason`` for
        graceful-degradation signalling to the frontend.
        """
        try:
            if not self.is_ready:
                raise RuntimeError(
                    "AI Service chưa sẵn sàng. Cấu hình GEMINI_API_KEYS."
                )

            max_results = getattr(data, "max_results", 15) or 15
            max_results = max(1, min(max_results, 30))
            pairs = (data.pairs or [])[:max_results]


            pairs_json = json.dumps(
                [p.model_dump(mode="json") for p in pairs],
                ensure_ascii=False,
            )

            region = getattr(data, "region", None)
            rtype = getattr(data, "type", None)
            pre_filter_parts = []
            if region:
                pre_filter_parts.append(f"Khu vực: {region}")
            if rtype:
                pre_filter_parts.append(f"Loại: {rtype}")
            pre_filter_info = ""
            if pre_filter_parts:
                pre_filter_info = f" (Đã lọc trước: {', '.join(pre_filter_parts)})"

            prompt = f"""Bạn là chuyên gia ghép nối nguồn lực (sách, thiết bị, giờ tình nguyện) đến nơi cần cho lĩnh vực giáo dục tại Việt Nam.{pre_filter_info}

Nhiệm vụ: Xếp hạng các cặp (nguồn lực ↔ yêu cầu) dưới đây theo mức độ phù hợp.
Các yếu tố cần xem xét:
1. **Khoảng cách**: nguồn lực và yêu cầu có cùng khu vực / sát nhau không?
2. **Khẩn cấp**: yêu cầu urgency cao nên được ưu tiên.
3. **Điều kiện**: resource_condition có đáp ứng preferred_min_condition không?
4. **Loại**: resource.type phải khớp với request.need_type.
5. **Tin cậy**: resource.is_verified hay không (ưu tiên verified).

Danh sách cặp đã pre-filter (tối đa {max_results}):
{pairs_json}

Trả về **mảng JSON** sau:
[{{resource_id, request_id, match_score (0-100), explanation (string), match_reasons: [string], next_steps: [string]}}]

- match_score: số thực 0-100, càng cao càng phù hợp.
- explanation: 1 câu giải thích ngắn gọn tại sao cặp này match.
- match_reasons: 2-3 lý do ngắn gọn.
- next_steps: 1-2 bước tiếp theo (ví dụ: "Liên hệ người cung cấp qua contact_method", "Xác nhận lịch giao nhận").
- Sắp xếp theo match_score giảm dần.
- Nếu không có cặp nào phù hợp, trả về mảng rỗng []."""

            response = await asyncio.to_thread(
                self._generate_text_with_fallback,
                prompt,
                temperature=0.3,
                max_tokens=2048,
                top_p=0.8,
            )
            result = self._extract_json(response)
            if result is None or not isinstance(result, list):
                raise RuntimeError("AI trả về JSON không hợp lệ cho rank_resource_matches.")


            clean = []
            for m in result:
                if isinstance(m, dict):
                    clean.append({
                        "resource_id": m.get("resource_id", ""),
                        "request_id": m.get("request_id", ""),
                        "match_score": float(m.get("match_score", 0)),
                        "explanation": m.get("explanation", ""),
                        "match_reasons": m.get("match_reasons", []) or [],
                        "next_steps": m.get("next_steps", []) or [],
                    })


            transport_plan = self._build_transport_schedule(clean)

            return {
                "ranked_matches": clean,
                "transport_plan": transport_plan,
                "degraded": False,
                "reason": None,
            }
        except Exception as e:
            print(f"Error in rank_resource_matches: {e}")
            return self._resource_exchange_fallback(data, str(e))


    def _build_transport_schedule(self, matches: list, base_time_iso: str = None) -> list:
        """Greedy constraint-based scheduler — Idea #18 T3.

        Goal: build a pickup schedule for the ranked matches such that:
          • each resource is picked up at most ONCE (no double-booking the
            same physical item / volunteer slot), and
          • each request is fulfilled at most ONCE.

        Strategy (greedy by priority):
          Iterate matches in score order. For each match, if neither its
          ``resource_id`` nor its ``request_id`` has been scheduled yet, assign
          the next sequential pickup slot (2-hour window, staggered by 2h).
          Conflicts (resource/request already allocated) are skipped — the
          resource/request will still show as a high-scoring match on the UI,
          the user just picks the next-best un-conflicted pair.

        This never raises — a scheduling failure degrades to a single slot
        per match (best-effort) so the UI always renders a plan.
        """
        import datetime as dt

        try:
            if base_time_iso:
                current = dt.datetime.fromisoformat(base_time_iso.replace("Z", "+00:00"))
            else:
                current = dt.datetime.now(dt.timezone.utc).replace(minute=0, second=0, microsecond=0) + dt.timedelta(hours=1)
        except Exception:
            current = dt.datetime.now(dt.timezone.utc).replace(minute=0, second=0, microsecond=0) + dt.timedelta(hours=1)

        slot_minutes = 120
        scheduled_resources = set()
        scheduled_requests = set()
        plan = []
        order = 1

        for m in matches:
            rid = m.get("resource_id", "")
            reqid = m.get("request_id", "")

            if rid in scheduled_resources or reqid in scheduled_requests:
                continue
            scheduled_resources.add(rid)
            scheduled_requests.add(reqid)
            start = current + dt.timedelta(minutes=(order - 1) * slot_minutes)
            plan.append({
                "resource_id": rid,
                "request_id": reqid,
                "pickup_datetime": start.isoformat(),
                "pickup_order": order,
            })
            order += 1

        return plan


    def _resource_exchange_fallback(self, data: "ResourceExchangeRequest", err: str = "") -> dict:
        """Graceful-degradation fallback when all LLM providers are down.

        Preserves the SQLite-side scoring produced by the backend (proximity +
        need_level + condition + availability → 0–100) and builds a greedy
        transport schedule in Python. Returns a valid-shaped dict with
        ``degraded=True`` so the router (and ultimately the frontend) can
        surface a helpful message instead of a 502 that blocks the feature.
        """
        reason = f"AI unavailable — graceful degradation ({err[:140]})"
        pairs = (data.pairs or [])[:15]

        template_matches = []
        for p in pairs:
            score = float(getattr(p, "match_score", 0) or 0)
            resource = getattr(p, "resource", None) or {}
            request = getattr(p, "request", None) or {}
            res_title = getattr(resource, "title", None)
            if not res_title and isinstance(resource, dict):
                res_title = resource.get("title")
            req_title = getattr(request, "title", None)
            if not req_title and isinstance(request, dict):
                req_title = request.get("title")
            reasons = list(getattr(p, "match_reasons", []) or [])
            if not reasons:
                reasons.append("Phù hợp về loại, khu vực và điều kiện (template).")
            template_matches.append({
                "resource_id": p.resource_id,
                "request_id": p.request_id,
                "match_score": round(score, 1),
                "explanation": (
                    f"Nguồn lực '{res_title or '?'}' "
                    f"phù hợp với nhu cầu '{req_title or '?'}' "
                    f"dựa trên trường hợp điểm số sơ bộ."
                ),
                "match_reasons": reasons,
                "next_steps": ["Liên hệ người cung cấp qua contact_method để xác nhận."],
            })

        template_matches.sort(key=lambda x: x["match_score"], reverse=True)
        transport_plan = self._build_transport_schedule(template_matches)

        return {
            "ranked_matches": template_matches,
            "transport_plan": transport_plan,
            "degraded": True,
            "reason": reason,
        }










    def _learning_path_fallback(self, data: "LearningPathRequest", err: str = "") -> dict:
        """Template-based learning path when all LLM providers are down."""
        role = getattr(data, "target_role", "AI Developer") or "AI Developer"
        level = getattr(data, "current_level", "Beginner") or "Beginner"
        steps = [
            {
                "step_number": 1,
                "title": f"Nền tảng cho {role}",
                "estimated_weeks": 4,
                "description": f"Bắt đầu với kiến thức cơ bản cần thiết cho vai trò {role} ở trình độ {level}.",
            },
            {
                "step_number": 2,
                "title": "Kỹ năng chuyên ngành",
                "estimated_weeks": 6,
                "description": "Phát triễn kỹ năng kỹ thuật và phần mềm liên quan.",
            },
            {
                "step_number": 3,
                "title": "Dự án thực tế",
                "estimated_weeks": 8,
                "description": "Xây dựng ít nhất một dự án cá nhân hoặc hợp tác để áp dụng kiến thức.",
            },
            {
                "step_number": 4,
                "title": "Phỏng vấn và phỏng trình bày",
                "estimated_weeks": 2,
                "description": " Chuẩn bị hồ sơ và kỹ năng phỏng vấn cho vai trò mục tiêu.",
            },
        ]
        total_months = round(sum(s["estimated_weeks"] for s in steps) / 4.0, 1)
        return {
            "target_role": role,
            "total_estimated_months": total_months,
            "steps": steps,
            "_degraded": True,
            "_reason": f"AI unavailable -- template fallback ({err[:140]})",
        }

    def _read_fallback_rows(self, sql: str, pg_sql: Optional[str] = None,
                            params: tuple = ()) -> List[Dict[str, Any]]:
        """Read rows for the template fallbacks from the live database.

        Production is Postgres (Supabase) — the bundled SQLite file only exists
        in the legacy ``DB_TYPE=sqlite`` path. Returns ``[]`` (never raises)
        when neither is reachable, so callers keep their honest empty state.
        """
        if _pg is not None and _pg.is_postgres():
            return _pg.query(pg_sql or sql, params)
        db_path = self._resolve_db_path()
        if not db_path:
            return []
        conn = None
        try:
            conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True, timeout=8)
            conn.row_factory = sqlite3.Row
            cur = conn.cursor()
            cur.execute(sql, params or ())
            return [dict(r) for r in cur.fetchall()]
        except Exception:
            return []
        finally:
            if conn is not None:
                try:
                    conn.close()
                except Exception:
                    pass

    def _resolve_db_path(self) -> Optional[str]:
        """Resolve the SQLite DB path across environments.

        Tries the configured ``self.sqlite_path`` first (container), then
        common local-dev relative paths, so fallback methods work both on
        container and under ``pytest`` run from ``ai-service/``.
        """
        if self._resolved_db_path is not None:
            return self._resolved_db_path
        candidates = [self.sqlite_path]

        _repo_root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
        candidates.append(os.path.join(_repo_root, "frontend", "public", "edumap.db"))
        candidates.append(os.path.join(os.path.dirname(_repo_root), "frontend", "public", "edumap.db"))
        candidates.append("../frontend/public/edumap.db")
        candidates.append("/app/frontend/public/edumap.db")
        for p in candidates:
            if p and os.path.exists(p):
                self._resolved_db_path = p
                return p
        self._resolved_db_path = None
        return None

    def _recommend_career_fallback(self, data: "CareerAnalysisRequest", err: str = "") -> list:
        """SQLite-based career recommendations (no LLM needed).

        Queries the real ``career_paths`` table from SQLite and matches the
        user's skills against each career's ``skills_required`` via keyword
        overlap. Returns up to 3 best matches with computed scores + radar
        charts — the same shape as the LLM response, just computed locally.

        On the host free plan (no API keys) this is the primary path, not a
        degraded fallback.
        """

        user_skills_raw = []
        if hasattr(data, "skills") and data.skills:
            user_skills_raw = data.skills if isinstance(data.skills, list) else [str(data.skills)]
        elif hasattr(data, "recent_keywords") and data.recent_keywords:
            user_skills_raw = data.recent_keywords if isinstance(data.recent_keywords, list) else [str(data.recent_keywords)]
        if not user_skills_raw and hasattr(data, "career_aspirations") and data.career_aspirations:
            user_skills_raw = data.career_aspirations if isinstance(data.career_aspirations, list) else [str(data.career_aspirations)]
        user_skills_lower = [str(s).lower().strip() for s in user_skills_raw if s]


        rows = self._read_fallback_rows(
            "SELECT title, field, description, skills_required, "
            "salary_range, demand_level FROM career_paths LIMIT 50",
            "SELECT title, field, description, "
            "CAST(skills_required AS TEXT) AS skills_required, "
            "salary_range, demand_level FROM career_paths LIMIT 50",
        )

        if not rows:
            return [
                {
                    "title": "Chưa có dữ liệu ngành nghề",
                    "match_score": 0,
                    "explanation": "Vui lòng cấu hình GEMINI_API_KEYS để nhận gợi ý AI chi tiết",
                    "missing_skills": [],
                    "demand_level": "Chưa rảnh",
                    "radar_chart": {"Technical": 0, "Soft Skills": 0, "Problem Solving": 0, "Language": 0, "Creativity": 0},
                    "_degraded": True,
                    "_reason": "Empty SQLite career_paths table",
                }
            ]


        scored = []
        for row in rows:
            req_skills_raw = []
            try:
                req_skills_raw = json.loads(row.get("skills_required", "[]"))
            except (json.JSONDecodeError, TypeError):
                req_skills_raw = str(row.get("skills_required", "")).split(",")
            req_skills_lower = [str(s).lower().strip() for s in req_skills_raw if s]

            matched = [s for s in req_skills_lower if any(
                us in s or s in us for us in user_skills_lower
            )]
            match_ratio = len(matched) / max(len(req_skills_lower), 1)
            match_score = int(70 + match_ratio * 30)

            missing = [s for s in req_skills_lower if not any(
                us in s or s in us for us in user_skills_lower
            )]


            radar = {"Technical": 0, "Soft Skills": 0, "Problem Solving": 0,
                     "Language": 0, "Creativity": 0}
            tech_kw = ["lập trình", "python", "sql", "git", "cấu trúc dữ liệu", "pytorch", "tensorflow",
                       "mlops", "plc", "scada", "robotics", "excel", "power bi", "tableau",
                       "phần mềm kế toán", "google ads", "seo", "content", "thiết kế"]
            soft_kw = ["giao tiếp", "sư phạm", "quản lý", "tuyển dụng", "phân tích dữ liệu"]
            ps_kw = ["toán học", "thống kê", "giải quyết vấn đề", "machine learning", "ai"]
            lang_kw = ["tiếng anh", "tiếng anh kỹ thuật", "ngoại ngữ"]
            creat_kw = ["thiết kế", "sáng tạo", "content", "marketing", "đổi mới"]

            for s in req_skills_lower:
                for kw in tech_kw:
                    if kw in s: radar["Technical"] += 20
                for kw in soft_kw:
                    if kw in s: radar["Soft Skills"] += 20
                for kw in ps_kw:
                    if kw in s: radar["Problem Solving"] += 20
                for kw in lang_kw:
                    if kw in s: radar["Language"] += 20
                for kw in creat_kw:
                    if kw in s: radar["Creativity"] += 20
            for k in radar:
                radar[k] = min(radar[k], 100)

            demand_map = {"cao": "Cao", "rất cao": "Rất Cao", "trung bình": "Trung bình"}
            scored.append({
                "title": row.get("title", "Không tên"),
                "match_score": match_score,
                "explanation": f"Ngành '{row.get('field', '')}': {row.get('description', '')[:200]}. "
                               f"Kỹ năng khớp: {len(matched)}/{len(req_skills_lower)}.",
                "missing_skills": missing[:5] if missing else [],
                "demand_level": demand_map.get(row.get("demand_level", "").lower(), row.get("demand_level", "Chưa rảnh")),
                "salary_range": row.get("salary_range", ""),
                "radar_chart": radar,
                "_degraded": True,
                "_reason": f"SQLite keyword match ({err[:100]})" if err else "SQLite fallback (offline)",
            })

        scored.sort(key=lambda x: x.get("match_score", 0), reverse=True)
        return scored[:3]

    def _summarize_material_fallback(self, data: "MaterialSummaryRequest", err: str = "") -> dict:
        """Template-based material summary when all LLM providers are down."""
        title = getattr(data, "title", "tài liệu") or "tài liệu"
        content = getattr(data, "content", "") or ""
        description = getattr(data, "description", "") or ""
        text = (content + " " + description)[:500]
        return {
            "summary": f"Tóm tắt tự động (chế độ ngoại tuyến): Tài liệu '{title}' cung cấp kiến thức cơ bản. Chi tiết: {text[:200]}...",
            "key_concepts": [{"concept": "Cốt lõi chính", "explanation": "Vui lòng đọc tài liệu gốc để biết chi tiết."}],
            "study_tips": ["Đọc toàn bộ tài liệu", "Tạo ghi chú cá nhân", "Thực hành ngay khi học"],
            "_degraded": True,
            "_reason": f"AI unavailable -- template fallback ({err[:140]})",
        }

    def _match_mentors_fallback(self, data: "MatchRequest", err: str = "") -> list:
        """SQLite-based mentor matching when all LLM providers are down.

        Queries the real ``mentors`` table and matches by specialties keyword
        overlap. AGENTS.md §6 notes mentors may be intentionally empty — in
        that case we return a helpful empty-state message (never fabricated
        mentors).
        """
        import sqlite3


        desired = []
        if hasattr(data, "specialties") and data.specialties:
            desired = data.specialties if isinstance(data.specialties, list) else [str(data.specialties)]
        elif hasattr(data, "skills") and data.skills:
            desired = data.skills if isinstance(data.skills, list) else [str(data.skills)]
        desired_lower = [str(s).lower().strip() for s in desired if s]

        rows = self._read_fallback_rows(
            "SELECT user_id, specialties, experience_years, rating_avg, "
            "total_sessions, is_verified, location FROM mentors LIMIT 50",
            "SELECT user_id::text AS user_id, CAST(specialties AS TEXT) AS specialties, "
            "experience_years, CAST(rating_avg AS DOUBLE PRECISION) AS rating_avg, "
            "total_sessions, is_verified, NULL::text AS location "
            "FROM mentors LIMIT 50",
        )

        if not rows:
            return [{
                "user_id": "empty",
                "name": "Chưa có mentor phù hợp",
                "match_score": 0,
                "explanation": 
                               "Hãy quay lại sau hoặc điều chỉnh từ khóa tìm kiếm.",
                "specialties": [],
                "rating": 0,
                "is_verified": False,
                "_degraded": True,
            }]

        scored = []
        for row in rows:
            specs_raw = row.get("specialties") or ""
            try:
                specs = json.loads(specs_raw) if isinstance(specs_raw, str) else (specs_raw or [])
            except (json.JSONDecodeError, TypeError):
                specs = str(specs_raw).split(",") if specs_raw else []
            specs_lower = [str(s).lower().strip() for s in specs if s]

            matched = [s for s in specs_lower if any(
                d in s or s in d for d in desired_lower
            )]
            match_ratio = len(matched) / max(len(specs_lower), 1)
            score = int(60 + match_ratio * 40)
            if row.get("is_verified"):
                score += 10
            score = min(score, 100)

            try:
                exp = int(row.get("experience_years") or 0)
            except (TypeError, ValueError):
                exp = 0
            score += min(exp * 2, 20)
            score = min(score, 100)

            scored.append({
                "user_id": str(row.get("user_id", "")),
                "name": f"Mentor #{str(row.get('user_id', ''))[-6:]}",
                "match_score": score,
                "explanation": f"Chuyên môn: {', '.join(specs_lower[:5])}. "
                               f"Kinh nghiệm: {exp} năm. Đánh giá: {row.get('rating_avg', 0)}/5.",
                "specialties": specs_lower[:5],
                "rating": row.get("rating_avg", 0) or 0,
                "is_verified": bool(row.get("is_verified", 0)),
                "_degraded": True,
            })

        scored.sort(key=lambda x: x.get("match_score", 0), reverse=True)
        return scored[:5]

    def _geo_analysis_fallback(self, data: "GeoDensityAnalysisRequest", hubs: list, err: str = "", stats: dict = None) -> dict:
        """Template-based geo analysis when all LLM providers are down.

        ``hubs`` may arrive as a GeoJSON ``FeatureCollection`` (the new shape
        returned by ``identify_education_hubs``) or as a legacy list of dicts.
        Count features robustly in either case.
        """
        city = getattr(data, "city", "khu vực này") or "khu vực này"
        if isinstance(hubs, dict):
            hub_count = len(hubs.get("features", []))
        else:
            hub_count = len(hubs or [])
        stats = stats or {}
        point_count = stats.get("total", len(getattr(data, "points", []) or []))
        by_category = stats.get("by_category") or {}
        top = sorted(by_category.items(), key=lambda kv: kv[1], reverse=True)[:4]
        detail = ", ".join(f"{name}: {count}" for name, count in top)
        density = stats.get("density_per_km2")

        summary = (
            f"Dữ liệu hiện có cho {city}: {point_count} địa điểm"
            + (f" ({detail})" if detail else "")
            + f", {hub_count} cụm."
            + (f" Mật độ {density} địa điểm/km²." if density is not None else "")
            + " Mô hình ngôn ngữ không khả dụng nên chỉ hiển thị số liệu đếm được."
        )

        recommendations = [f"Đã có {count} địa điểm loại {name}." for name, count in top if count > 0]

        return {
            "summary": summary,
            "density_score": density,
            "recommendations": recommendations,
            "_degraded": True,
            "_reason": f"AI unavailable -- template fallback ({err[:140]})",
        }

    def _suggestions_fallback(self, err: str = "") -> list:
        """No invented careers when every provider is down.

        Returning canned titles with made-up ``match_score`` values made the
        dashboard read as a personalised AI ranking ("AI Engineer 85%"). With
        no model and no user signal there is nothing honest to rank, so the
        list is empty and the UI shows its empty state.
        """
        print(f"[suggestions] AI unavailable — trả danh sách rỗng ({err[:140]})")
        return []


    async def moderate_text(self, text: str) -> dict:
        """Moderate user-generated content.

         Uses the configured chat provider. When it is unavailable
        conservative safe result (rather than raising) so the community
        router can keep operating. Content reaching this method has already
        passed the regex Layer-1 pre-filter in ``moderation.py`` which catches
        profanity and PII -- the degraded path simply trusts that pre-filter.
        """
        prompt = f"""
        Bạn là chuyên gia kiểm duyệt nội dung cho nền tảng giáo dục EduMap.
        Hãy phân tích văn bản sau: "{text}"

        Các tiêu chí vi phạm:
        1. Ngôn từ thù ghét, thô tục, xúc phạm.
        2. Quảng cáo rác (Spam) không liên quan đến giáo dục.
        3. Các liên kết (links) có dấu hiệu lừa đảm hoặc mã độc.
        4. Nội dung nhạy cảm hoặc không phù hợp với môi trường học đường.

        Trả về JSON: {{is_safe: boolean, confidence: float, flags: [string], reason: string}}
        """
        try:
            if not self.is_ready:
                raise RuntimeError(
                    "AI Service chưa sẵn sàng. Cấu hình GEMINI_API_KEYS."
                )
            response = await asyncio.to_thread(
                self._generate_text_with_fallback, prompt,
                temperature=0.3, max_tokens=512, top_p=0.8,
            )
            result = self._extract_json(response)
            if result is None:
                raise RuntimeError("AI trả về JSON không hợp lệ cho moderate_text.")
            return result
        except Exception as e:
            print(f"Error in moderate_text: {e}")




            return {
                "is_safe": True,
                "confidence": 0.3,
                "flags": [],
                "reason": f"AI unavailable -- passed regex pre-filter only ({str(e)[:140]})",
            }

    async def get_suggestions(self) -> list:
        """Generate AI career suggestions. Falls back to template suggestions when all providers are down."""
        try:
            if not self.is_ready:
                raise RuntimeError("AI Service chưa sẵn sàng.")
            prompt = "Generate an array of 3 AI career suggestions. Each suggestion should be a JSON object with fields: title, description, match_score (0-100)."
            response = await asyncio.to_thread(self._generate_text_with_fallback, prompt, temperature=0.3, max_tokens=512)
            result = self._extract_json(response)
            if result is None or not isinstance(result, list):
                raise RuntimeError("AI trả về JSON không hợp lệ cho get_suggestions.")
            return result
        except Exception as e:
            print(f"Error in get_suggestions: {e}")
            return self._suggestions_fallback(str(e))

    async def match_opportunities(self, data: "OpportunityMatchRequest") -> dict:
        """NLP-powered opportunity matching for the Opportunity Radar (F-16b).

        The backend has ALREADY pre-filtered candidates (status, deadline >
        today, soft-delete, optional type/field keyword) via SQLite — this
        method only needs to:
          1. Extract eligibility criteria (GPA, major, skills, language,
             experience) from each opportunity's free-text description.
          2. Compute a match_score (0-100) and confidence (0-1, threshold 0.6)
             against the user's profile (major, skills, interests, location,
             optional gpa).
          3. Build a per-opportunity document checklist and match reasons.
          4. Filter expired deadlines (defence-in-depth) and sort by score.

        Candidates are processed in batches of <=8 to keep each LLM call within
        the embedding/RAG timeout budget on the free container plan.

        On any failure (all providers down, JSON parse error, timeout) the
        method degrades to a pure keyword heuristic
        (``_opportunity_match_fallback``) so the frontend radar always returns
        something usable.
        """
        try:
            profile = getattr(data, "user_profile", None)
            if not profile:
                raise RuntimeError("Missing user_profile in opportunity match request")

            opportunities = getattr(data, "opportunities", None) or []
            if not opportunities:
                return self._empty_match_response(profile)





            if not self.is_ready:
                return self._opportunity_match_fallback(profile, opportunities, "No LLM provider")


            BATCH = 8
            user_id = _profile_id(profile)

            all_matches: list = []
            import datetime as _dt
            now_dt = _dt.datetime.now()

            for i in range(0, len(opportunities), BATCH):
                batch = opportunities[i : i + BATCH]
                batch_matches = await asyncio.to_thread(self._match_batch, profile, batch)
                all_matches.extend(batch_matches)


            live = [
                m for m in all_matches
                if not m.get("deadline") or _safe_date(m["deadline"]) > now_dt
            ]
            live.sort(key=lambda m: m["match_score"], reverse=True)

            return {
                "user_id": user_id,
                "matches": live,
                "total": len(live),
                "filtered_count": len(all_matches) - len(live),
                "degraded": False,
                "reason": None,
            }
        except Exception as e:
            print(f"Error in match_opportunities: {e}")
            profile = getattr(data, "user_profile", None)
            opportunities = getattr(data, "opportunities", None) or []
            return self._opportunity_match_fallback(profile, opportunities, str(e))

    def _match_batch(self, profile: Any, batch: list) -> list:
        """Score a single batch (<=8 candidates) with one LLM prompt.

        Synchronous helper intended to be called from ``asyncio.to_thread``
        so the event loop is not blocked during the HTTP round-trip.
        """
        profile_json = _to_json(profile)
        batch_json = _to_json(batch)

        prompt = f"""Bạn là chuyên gia tư vấn học tập và việc làm tại Việt Nam.
Hãy phân tích hồ sơ người dùng và một danh sách cơ hội (học bổng, thực tập, công việc, cuộc thi...) và trả về điểm số phù hợp.

Hồ sơ người dùng:
{profile_json}

Danh sách cơ hội (đã được lọc trước theo deadline và trạng thái):
{batch_json}

Nhiệm vụ: Với mỗi cơ hộp, hãy:
1. Trích xuất điều kiện (extracted_criteria): required_gpa (số thực hoặc null), required_major (chuỗi hoặc null), required_skills (mảng), required_language (chuỗi hoặc null), required_experience (chuỗi hoặc null), is_team_based (bool hoặc null).
2. Tính match_score (0-100): càng cao càng phù hợp, dựa trên major, skills, interests, location, gpa so với required_*.
3. Tính confidence (0-1): mức độ tự tin của điểm số. >=0.6 là tin cậy.
4. confidence_level: "high" nếu confidence >= 0.6, "medium" 0.4-0.6, "low" < 0.4.
5. is_eligible: true nếu score >= 60 (ngưỡng trước deadline).
6. match_reasons: 2-3 lý do ngắn bằng tiếng Việt.
7. checklist: danh sách tài liệu cần chuẩn bị (tiếng Việt).

LƯU Ý:
- Nếu một cơ hộp đã hết hạn (deadline < hôm nay), loại khỏi kết quả.
- Nếu không đủ thông tin để đánh giá, confidence thấp.
- Chỉ trả về JSON dưới đây, không giải thích thêm.

JSON kết quả:
[{{id, title, organization, type, url, deadline, region, match_score, confidence, confidence_level, is_eligible, extracted_criteria: {{required_gpa, required_major, required_skills, required_language, required_experience, is_team_based}}, match_reasons: [string], checklist: [string]}}]"""

        response = self._generate_text_with_fallback(prompt, temperature=0.3, max_tokens=2048, top_p=0.8)
        result = self._extract_json(response)

        if result is None or not isinstance(result, list):
            raise RuntimeError("AI trả về JSON không hợp lệ cho match_opportunities.")

        clean = []
        for m in result:
            if isinstance(m, dict):
                clean.append({
                    "id": str(m.get("id", "")),
                    "title": m.get("title", ""),
                    "organization": m.get("organization", ""),
                    "type": m.get("type", "other"),
                    "url": m.get("url") or None,
                    "deadline": m.get("deadline") or None,
                    "region": m.get("region", ""),
                    "match_score": max(0, min(100, float(m.get("match_score", 0)))),
                    "confidence": max(0.0, min(1.0, float(m.get("confidence", 0.0)))),
                    "confidence_level": m.get("confidence_level", "low"),
                    "is_eligible": bool(m.get("is_eligible", False)),
                    "extracted_criteria": m.get("extracted_criteria", {}) or {},
                    "match_reasons": m.get("match_reasons", []) or [],
                    "checklist": m.get("checklist", []) or [],
                })
        return clean

    def _opportunity_match_fallback(self, profile: Any, opportunities: list, err: str = "") -> dict:
        """Keyword-based graceful-degradation fallback when all LLM providers are down.

        Runs a simple keyword-overlap match between the user's major, skills
        and interests and each opportunity's text. Every match is tagged
        ``_degraded`` (stripped by the router) and confidence is capped low
        so the frontend shows a "low confidence" badge.
        """
        reason = f"AI unavailable -- template fallback ({err[:140]})"
        import datetime as _dt

        major = ""
        skills: list = []
        interests: list = []
        location = ""

        if isinstance(profile, dict):
            major = profile.get("major", "") or ""
            skills = profile.get("skills", []) or []
            interests = profile.get("interests", []) or []
            location = profile.get("location", "") or ""
        else:
            major = getattr(profile, "major", "") or ""
            skills = list(getattr(profile, "skills", []) or [])
            interests = list(getattr(profile, "interests", []) or [])
            location = getattr(profile, "location", "") or ""

        profile_terms = [major] + list(skills) + list(interests)
        profile_terms = [str(t).lower() for t in profile_terms if t]
        region_lower = str(location).lower()

        now = _dt.datetime.now()
        matches = []
        for opp in opportunities or []:
            opp_dict = opp if isinstance(opp, dict) else _to_dict(opp)
            dl = opp_dict.get("deadline")
            if dl and _safe_date(dl) <= now:
                continue
            text = f"{opp_dict.get('title','')} {opp_dict.get('description','')} "
            text += f"{opp_dict.get('requirements','')} {opp_dict.get('organization','')} "
            text += f"{' '.join(opp_dict.get('field_tags', []) or [])}"
            text_lower = text.lower()

            score = 0
            reasons: list = []
            for term in profile_terms:
                if term and term in text_lower:
                    score += 12
                    if len(reasons) < 4:
                        reasons.append(f"Khớp: {term.capitalize()}")
            if region_lower and (
                opp_dict.get("region", "").lower().find(region_lower) >= 0
                or text_lower.find(region_lower) >= 0
            ):
                score += 15
                if len(reasons) < 4:
                    reasons.append("Khu vực phù hợp")
            score = min(100, score)
            if not reasons:
                reasons = ["Dựa trên từ khóa hồ sơ"]

            matches.append({
                "id": str(opp_dict.get("id", "")),
                "title": opp_dict.get("title", ""),
                "organization": opp_dict.get("organization", ""),
                "type": opp_dict.get("type", "other"),
                "url": opp_dict.get("url") or None,
                "deadline": dl,
                "region": opp_dict.get("region", ""),
                "match_score": score,
                "confidence": 0.3,
                "confidence_level": "low",
                "is_eligible": score >= 40,
                "extracted_criteria": {},
                "match_reasons": reasons,
                "checklist": _build_checklist(opp_dict, text_lower),
                "_degraded": True,
                "_reason": reason,
            })

        matches.sort(key=lambda m: m["match_score"], reverse=True)
        return {
            "user_id": _profile_id(profile),
            "matches": matches,
            "total": len(matches),
            "filtered_count": len(opportunities or []) - len(matches),
            "degraded": True,
            "reason": reason,
        }

    def _empty_match_response(self, profile: Any) -> dict:
        return {
            "user_id": _profile_id(profile),
            "matches": [],
            "total": 0,
            "filtered_count": 0,
            "degraded": False,
            "reason": "Không có cơ hộp nào khả dụng để khớp.",
        }


def _profile_id(profile: Any) -> str:
    if isinstance(profile, dict):
        return profile.get("id", "unknown")
    return getattr(profile, "id", "unknown")


def _to_json(obj: Any) -> str:
    """Serialise Pydantic models / dicts to a compact JSON string."""
    if obj is None:
        return "{}"
    if isinstance(obj, dict):
        return json.dumps(obj, ensure_ascii=False, default=str)
    if hasattr(obj, "model_dump"):
        return json.dumps(obj.model_dump(mode="json"), ensure_ascii=False, default=str)
    if hasattr(obj, "json") and callable(obj.json):
        try:
            return json.dumps(obj.json(), ensure_ascii=False, default=str)
        except Exception:
            pass
    return json.dumps(obj, ensure_ascii=False, default=str)


def _to_dict(obj: Any) -> dict:
    if obj is None:
        return {}
    if isinstance(obj, dict):
        return obj
    if hasattr(obj, "model_dump"):
        return obj.model_dump(mode="json")
    return dict(vars(obj)) if hasattr(obj, "__dict__") else {}


def _safe_date(val: Any):
    """Parse a date string defensively; returns datetime or a minimal sentinel."""
    import datetime as _dt
    if val is None:
        return None
    if isinstance(val, _dt.datetime):
        return val
    if isinstance(val, _dt.date):
        return _dt.datetime.combine(val, _dt.time.min)
    try:
        s = str(val)

        s = s.replace("Z", "+00:00").split("+")[0].split(".")[0] if "T" in s else s
        return _dt.datetime.fromisoformat(s)
    except Exception:
        return _dt.datetime.min


def _build_checklist(opp: dict, text_lower: str) -> list:
    items = ["Hồ sơ cá nhân / CV"]
    if any(k in text_lower for k in ("điểm", "gpa", "xếp loại")):
        items.append("Bảng điểm (GPA) / Bằng cấp")
    if any(k in text_lower for k in ("tiếng anh", "ielts", "toefl", "ngoại ngữ")):
        items.append("Chứng chỉ ngoại ngữ (IELTS/TOEFL/Tiếng Anh)")
    if any(k in text_lower for k in ("bài luận", "personal statement", "luận văn")):
        items.append("Bài luận cá nhân")
    if any(k in text_lower for k in ("portfolio", "dự án", "project")):
        items.append("Portfolio / dự án")
    if any(k in text_lower for k in ("thư giới thiệu", "recommendation")):
        items.append("Thư giới thiệu")
    if opp.get("type") == "scholarship":
        items.append("Bản sao bằng cấp + Chứng nhận hành vi")
    return items


llm_service = LLMService()
