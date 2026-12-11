# Env sync — one template per platform

EduMap runs on three platforms. Each has its own env template so a secret is
never copied to the wrong service.

| Platform | File |
|---|---|
| Vercel (FE + BFF) | `deploy/vercel.env.example` |
| Render `edumap-api` (Rust) | `deploy/render-api.env.example` |
| Render `edumap-ai` (FastAPI) | `deploy/render-ai.env.example` |
| All platform mapping / rationale | this file |

## What reads what

- **`JWT_SECRET`** — verified/issued by the Rust backend (`backend/src/common/auth.rs`)
  **and** read by the Vercel BFF (`frontend/src/lib/auth-utils.ts`). It must be
  byte-for-byte identical on both, otherwise every `requireAuth()` BFF route
  answers 401.
- **`BACKEND_URL`** — Vercel only. The BFF rewrites `/api/:path` to
  `${BACKEND_URL}/api/:path`.
- **`AI_SERVICE_URL`** — set on both Vercel (direct BFF proxying) and
  `edumap-api` (Rust → ai-service). On Render free tier the Rust service uses the
  **public** ai-service URL, because free web services cannot receive private
  network requests.
- **`ENABLE_DEV_LOGIN` / `DEV_USER_EMAIL` / `DEV_USER_PASSWORD`** — `edumap-api`
  only. `/api/config` reports `devLoginEnabled` to the frontend, and `dev_login`
  requires the passphrase. **Leave `ENABLE_DEV_LOGIN` unset in production.**
  `DEV_LOGIN_ALLOW_ADMIN=true` is additionally required for dev-login to mint an
  admin token — never set it on a public deployment.
- **`GEMINI_API_KEYS` / `GEMINI_MODELS` / `GEMINI_EMBED_MODEL`** — `edumap-ai`
  only. Quota is per project, so multiple keys must come from different projects.
- **`AI_API_KEY`** — set the **same value** on `edumap-api` and `edumap-ai`. When
  set, ai-service requires the `X-API-Key` header on `/api/*` and the Rust
  backend sends it; when empty the gate is off.
- **`SUPABASE_URL` / `SUPABASE_SERVICE_KEY` / `SUPABASE_STORAGE_BUCKET`** —
  `edumap-api` only (media uploads). Without them uploads land on the ephemeral
  Render disk and vanish on restart.
- **`DB_*`** — `edumap-api`, `edumap-ai`, and the GitHub Actions crawl workflow.
  Never on Vercel.

## Dead / legacy keys (kept only as explicit "not used" markers)

`HF_TOKEN`, `ORS_API_KEY`, `GOOGLE_CLIENT_SECRET`, `GOOGLE_PROJECT_ID`,
`GOOGLE_AUTH_URI`, `GOOGLE_TOKEN_URI`, `GOOGLE_AUTH_PROVIDER_CERT_URL` are read
by no code (Google login uses the GIS credential decoded in
`backend/src/modules/auth.rs`; routing uses `ROUTING_SERVICE_URL`; local models
were removed 2026-11-08).

## Rotation checklist

1. `JWT_SECRET` → update Vercel **and** `edumap-api` together (forces re-login).
2. `GEMINI_API_KEYS` → `edumap-ai` only.
3. `DB_*` → Supabase + `edumap-api` + `edumap-ai` + GitHub Actions secrets.
4. `AI_API_KEY` → `edumap-api` **and** `edumap-ai` together.
