---
title: EduMap — Vietnam Education Map
emoji: 🎓
colorFrom: blue
colorTo: indigo
sdk: docker
app_port: 7680
language: vi
license: apache-2.0
tags:
  - education
  - vietnam
  - schools
  - libraries
  - wifi
  - open-data
  - map
  - career
---

# 🎓 EduMap — Vietnam Education & Career Map

Bản đồ giáo dục & cơ hội việc làm Việt Nam — ứng dụng web full-stack.

## 🏗️ Kiến trúc hệ thống

```
┌────────────────────────────────────────────────────────────┐
│  Frontend: Next.js 14 — Vercel (public)                    │
│                                                            │
│  Render (2 Docker service, deploy qua GitHub Actions):     │
│  ├─ edumap-api  Rust (axum + sqlx)  :3000  ← public        │
│  └─ edumap-ai   FastAPI             :8000  ← public        │
│                                                            │
│  Database: PostgreSQL (Supabase), 103 tables               │
│            (backend/src/database/schema.sql)               │
│  Crawler:  Python (GitHub Actions crawl-nightly hằng đêm)  │
└────────────────────────────────────────────────────────────┘
```

> Backend là **Rust (axum + sqlx)** trên cổng 3000; ai-service là **FastAPI**
> trên cổng 8000; frontend Next.js chạy trên **Vercel** và gọi backend qua BFF.
> Deploy: GitHub Actions `render-deploy.yml` build 2 image (`edumap-api`,
> `edumap-ai`), đẩy lên GHCR rồi Render pull image về chạy.
> Root `Dockerfile` + `docker-compose.yml` chỉ là đường single-container
> legacy, không phải đường deploy production.

## 🐳 Chạy local

> **📌 Chính sách triển khai (bắt buộc):** Dự án **chỉ chạy production trên container của host**. Môi trường local **chỉ dùng để code, đọc code và chạy unit test** — không phải môi trường tham chiếu cho hành vi runtime. Mọi fix phải được kiểm chứng sau khi deploy. Secrets production nằm ở **host → Secret Settings**, không nằm trong `.env` local. Xem thêm `AGENTS.md`.

> Database production là **PostgreSQL (Supabase)**. Local không có DB —
> chỉ chạy Python unit test (`pytest ai-service/tests`), không chạy server.

### Embedding / RAG trên host

(Không có provider embedding mặc định — khi chưa cấu hình, RAG bỏ qua bước
semantic search và chatbot trả lời bằng LLM hoặc template.)
Các biến dùng để giới hạn thời gian (tránh 1 provider treo làm hỏng chat):

| Biến | Mặc định | Ý nghĩa |
|------|----------|---------|
| `EMBED_GLOBAL_TIMEOUT_SECONDS` | `6` | Tổng thời gian cho cả chuỗi embedding |
| `EMBED_PROVIDER_TIMEOUT_SECONDS` | `4` | Thời gian tối đa cho 1 provider |
| `RAG_TIMEOUT_SECONDS` | `8` | Giới hạn cứng cho bước RAG trong chat |
| `EMBED_PROVIDER_TIMEOUT_SECONDS` | `4` | Thời gian tối đa cho 1 provider embedding |

> Giữ các giá trị này **dưới 10s** (timeout stream của backend AI proxy). Nếu RAG quá hạn,
> chatbot vẫn trả lời bằng kiến thức LLM thay vì treo/để bong bóng chat rỗng.


## ⚙️ Environment Variables (host Secrets)

| Secret | Mô tả | Bắt buộc |
|--------|------|---------|
| `JWT_SECRET` | JWT signing key | ✅ |
| `ORS_API_KEY` | OpenRouteService routing | ⚠️ (có fallback Haversine) |
| `GOOGLE_CLIENT_ID` | OAuth client ID | ⚠️ |

> ⚠️ `NEXT_PUBLIC_API_URL` đã được đặt mặc định trong Dockerfile. `NEXT_PUBLIC_GOOGLE_CLIENT_ID` và `GOOGLE_CLIENT_ID` **KHÔNG** được hardcode — bạn **phải** thêm chúng vào host → Settings → Secrets (hoặc truyền qua `-e` khi chạy `docker run`).
>
> Bảng biến đầy đủ theo từng nền tảng: `deploy/vercel.env.example`,
> `deploy/render-api.env.example`, `deploy/render-ai.env.example`; lý do và
> checklist xoay khoá: `deploy/ENV_SYNC.md`; quy trình deploy: `deploy/RENDER_DEPLOY.md`.

## 📊 Evaluation

Số liệu đo được (classifier, dedupe, verification, độ trễ) nằm ở
`EVALUATION.md`; chạy lại bằng `python3 scripts/eval/run_all.py`
(thêm `EDUMAP_API=https://<host>` để đo trên production).

Mô hình dữ liệu (bảng nào được ghi, bảng nào là seed, bảng nào reserved) nằm ở
`DATA_MODEL.md`.

## 📡 API Endpoints

| Endpoint | Method | Mô tả |
|----------|--------|-------|
| `/` | GET | Web app |
| `/hackathon` | GET | Devpost hackathons (30 items) |
| `/api/health` | GET | Health check |
| `/api/map/pois` | GET | 1000+ POIs (schools, libraries, etc.) |
| `/api/map/routing/route` | GET | Directions (ORS API + Haversine fallback) |
| `/api/career/jobs` | GET | Job listings (from crawler) |
| `/api/pins` | GET | User pins |

## 🔄 CI/CD

- **Source**: https://github.com/NgocTanCSE/EduMap
- **Build**: GitHub Actions `.github/workflows/render-deploy.yml` build 2 Docker image (`edumap-api` Rust, `edumap-ai` FastAPI), push lên GHCR
- **Deploy**: Render pull image bằng `render deploys create --image` (frontend Next.js deploy trên Vercel)

## License

Mã nguồn và cấu hình được cấp phép **Apache License 2.0** — xem file `LICENSE`.

Mỗi file source có header SPDX 4 dòng:

```
SPDX-License-Identifier: Apache-2.0
Copyright 2026 NgocTanCSE and contributors
```

Phạm vi: `.ts`, `.tsx`, `.js`, `.mjs`, `.py`, `.rs`, `.sql`, `.sh`, `.bat`,
`.toml`, `Dockerfile`, `.conf`, `.yml`. File do công cụ sinh (`next-env.d.ts`)
và asset nhị phân/ảnh không mang header.

Nội dung dữ liệu bên thứ ba (OpenStreetMap, OpenLibrary, RSS báo chí…) giữ
license gốc của nguồn đó, ghi trong trường `source_url` của từng bản ghi.
