# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 NgocTanCSE and contributors
#
# Licensed under the Apache License, Version 2.0; see LICENSE.

from fastapi import APIRouter, HTTPException
from fastapi.responses import StreamingResponse
from models.chat_models import ChatRequest, ChatResponse, SourceDocument
from services.llm_service import llm_service
from services.db_service import db_service
from services import query_log
import json
import asyncio







router = APIRouter(prefix="/api/ai/chat", tags=["1. AI RAG Chat"])

@router.post("", response_model=ChatResponse)
@router.post("/", response_model=ChatResponse)
async def chat_endpoint(request: ChatRequest):


    try:
        history_dicts = [{"role": msg.role, "content": msg.content} for msg in request.history]

        response_data = await llm_service.chat_with_rag(
            message=request.message,
            history=history_dicts,
            context=request.context
        )

        sources_list = []
        for src in response_data.get("sources", []):
            sources_list.append(SourceDocument(
                doc_id=src.get("doc_id", ""),
                title=src.get("title", ""),
                snippet=src.get("snippet", "")
            ))

        reply = response_data.get("reply", "Lỗi phản hồi")

        # Anonymised log for the Question Gap report (Idea #17). Best-effort.
        query_log.record_turn(
            user_id=request.user_id,
            query_text=request.message,
            reply=reply,
            sources=response_data.get("sources", []),
            degraded=bool(response_data.get("degraded", False)),
        )

        if request.user_id and db_service is not None:
            db_service.save_chat_history(
                user_id=request.user_id,
                message=request.message,
                response=reply,
                sources=response_data.get("sources", []),
                context=request.context
            )

        return ChatResponse(reply=reply, sources=sources_list)
    except Exception as e:
        print(f"Error in chat_endpoint: {e}")
        raise HTTPException(status_code=503, detail="AI Service không khả dụng, vui lòng thử lại sau.")

@router.get("/history")
async def get_chat_history(user_id: str, limit: int = 50):
    try:

        if db_service is None:
            return {"history": []}
        history = db_service.get_chat_history(user_id, limit)
        history_data = []
        for record in history or []:
            history_data.append({
                "id": record.get("id"),
                "message": record.get("message"),
                "response": record.get("response"),
                "sources": record.get("context", {}).get("sources", []) if record.get("context") else [],
                "created_at": record.get("created_at").isoformat() if record.get("created_at") else None
            })
        return {"history": history_data}
    except Exception as e:
        print(f"Error fetching chat history: {e}")
        raise HTTPException(status_code=503, detail="Lỗi khi lấy lịch sử chat.")

@router.post("/stream")
async def chat_stream_endpoint(request: ChatRequest):
    """Chat RAG với streaming (SSE) — trả về từng token thực sự real-time.

    Sử dụng chat_with_rag_stream để nhận token từng ký tự từ provider chat
    (stream=True) qua curl --ipv4 --insecure, thay thế approach cũ
    (gửi toàn bộ response rồi split thành từng từ với delay 50ms).
    """
    async def generate_stream():
        try:
            history_dicts = [{"role": msg.role, "content": msg.content} for msg in request.history]

            collected_sources: list = []
            reply_parts: list[str] = []
            async for sse_chunk in llm_service.chat_with_rag_stream(
                message=request.message,
                history=history_dicts,
                context=request.context
            ):
                text = sse_chunk[6:] if sse_chunk.startswith("data: ") else sse_chunk
                try:
                    payload = json.loads(text.strip())
                except (ValueError, TypeError):
                    payload = None
                if isinstance(payload, dict):
                    if isinstance(payload.get("sources"), list) and payload["sources"]:
                        collected_sources = payload["sources"]
                    if payload.get("token") and not payload.get("meta"):
                        reply_parts.append(str(payload["token"]))
                yield sse_chunk

            # One anonymised log per completed streamed turn (Idea #17).
            query_log.record_turn(
                user_id=request.user_id,
                query_text=request.message,
                reply="".join(reply_parts),
                sources=collected_sources,
                degraded=not reply_parts,
            )











        except Exception as e:
            print(f"Error in chat_stream: {e}")
            error_chunk = {
                "error": str(e),
                "token": "Hệ thống AI đang gặp sự cố. Vui lòng thử lại.",
                "is_final": True,
                "done": True
            }
            yield f"data: {json.dumps(error_chunk)}\n\n"

    return StreamingResponse(
        generate_stream(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no"
        }
    )

@router.post("/stream-simple")
async def chat_stream_simple_endpoint(request: ChatRequest):
    """Chat RAG streaming đơn giản — trả về chunks."""
    try:
        history_dicts = [{"role": msg.role, "content": msg.content} for msg in request.history]

        response_data = await llm_service.chat_with_rag(
            message=request.message,
            history=history_dicts
        )
        reply = response_data.get("reply", "")
        sources = response_data.get("sources", [])

        chunk_size = 50
        chunks = [reply[i:i+chunk_size] for i in range(0, len(reply), chunk_size)]

        async def generate_chunks():
            for i, chunk in enumerate(chunks):
                yield f"data: {json.dumps({'chunk': chunk, 'is_final': i == len(chunks) - 1})}\n\n"
                await asyncio.sleep(0.1)
            yield f"data: {json.dumps({'sources': sources, 'done': True})}\n\n"

        return StreamingResponse(
            generate_chunks(),
            media_type="text/event-stream"
        )
    except Exception as e:
        raise HTTPException(status_code=503, detail=str(e))
