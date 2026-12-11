# Deploying EduMap on Render (free tier)

Render hosts **two image-backed web services** (Rust API + FastAPI AI). Images
are built by GitHub Actions and pulled by Render; Render never compiles the Rust
binary itself. See `render.yaml` for the blueprint and
`.github/workflows/render-deploy.yml` for the pipeline.

> Free tier: services sleep after ~15 min idle, so the first request after a
> sleep takes 30–60 s. A single 503 on a cold start is expected.

## 1. Prerequisites

- GitHub repo secrets (Settings → Secrets and variables → Actions):

  | Secret | Purpose |
  |---|---|
  | `RENDER_API_KEY` | Render account → API Keys |
  | `RENDER_SERVICE_ID_API` | `edumap-api` service id (dashboard URL) |
  | `RENDER_SERVICE_ID_AI` | `edumap-ai` service id |
  | `DB_HOST`, `DB_PORT`, `DB_USERNAME`, `DB_PASSWORD`, `DB_DATABASE` | Supabase (session pooler, port 6543) |
  | `TAVILY_API_KEY` | Optional — news/POI crawlers |

- GHCR packages `edumap-api` / `edumap-ai` must be pullable by Render (make them
  public, or add a Render registry credential and reference it in `render.yaml`).

## 2. Turn off Auto-Deploy

Render Dashboard → each service → Settings → Build and Deploy → **Auto-Deploy:
OFF**, so only the GitHub Actions workflow deploys (no racing builds).

## 3. Set env vars

Use the per-platform templates:
- `deploy/render-api.env.example` → `edumap-api`
- `deploy/render-ai.env.example` → `edumap-ai`
- `deploy/vercel.env.example` → Vercel

`JWT_SECRET` must match between Vercel and `edumap-api`.
Leave `ENABLE_DEV_LOGIN` unset in production.

## 4. Deploy

Push to `main`. The workflow:

1. builds `ghcr.io/<owner>/edumap-api:<sha>` from `./backend`,
2. builds `ghcr.io/<owner>/edumap-ai:<sha>` from `./ai-service`,
3. pushes both to GHCR,
4. runs `render deploys create --image <image> --wait --confirm` for each service.

Watch the Actions tab; on failure the "Dump recent logs" step prints the Render
logs (`render logs -o text`).

## 5. Migrations

Apply the idempotent SQL once against Supabase (or let the nightly crawl workflow
run `all_migrations.sql`):

```bash
pg_dump -Fc "$SUPABASE_URL" > backup.dump      # backup first
psql "$SUPABASE_URL" -f backend/src/database/migrations/all_migrations.sql
```

## 6. Verify

```bash
./scripts/smoke_render.sh https://edumap-api-lgub.onrender.com https://edumap-ai-0xlt.onrender.com
```

- `GET /api/health` → 200
- `GET {AI}/health` → 200 with `db_ready: true`
- `GET /api/map/pois?minLat=10.3&maxLat=11.6&minLng=106.3&maxLng=107.6` → 200

## 7. Rollback

Re-run the workflow on a previous commit, or:

```bash
render deploys create --image ghcr.io/<owner>/edumap-api:<previous-sha> --confirm
```
