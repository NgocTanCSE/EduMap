# backend — EduMap API (Rust / axum / sqlx)

This is the whole API server. It is **Rust only** — there is no Node/TypeScript
source here and no `package.json`. (The NestJS backend was replaced by this crate
on 2026-11-11; see `AGENTS.md` §19.)

## Layout

```
backend/
├─ Cargo.toml            # dependencies (axum, sqlx, …)
├─ Cargo.lock            # committed; the Docker build uses --locked
├─ rust-toolchain.toml   # pinned toolchain + musl target
├─ .cargo/config.toml    # musl-gcc linker, jobs = 1
├─ Dockerfile            # musl static build → debian runtime image
├─ fonts/                # embedded fonts for PDF certificates
└─ src/
   ├─ main.rs            # server bootstrap (pool, notifications hub, JWKS)
   ├─ router.rs          # every `/api/*` route
   ├─ config.rs          # env configuration
   ├─ common/            # auth, error envelope, response, rate limit, SSE hub
   ├─ db/                # pool + tolerant row readers
   ├─ dto/               # request-body structs
   ├─ modules/           # one file per feature module
   ├─ utils/             # image compression, …
   └─ database/
      ├─ schema.sql      # full schema (reference + fresh installs)
      ├─ seed.sql        # demo data (login accounts, etc.)
      └─ migrations/     # idempotent SQL migrations, run by hand / nightly CI
```

## Build & check

```bash
# local (no musl cross toolchain needed)
cargo check --offline
cargo test --offline

# production image (musl static, via the Dockerfile)
docker build -t edumap-api .
```

Run locally (needs a Postgres URL in `DB_HOST`/`DB_*` or `DATABASE_URL`):

```bash
BACKEND_PORT=3000 JWT_SECRET=dev-change-me cargo run
```

## Database

Production is Postgres (Supabase). Schema lives in `src/database/schema.sql`;
incremental changes are idempotent files in `src/database/migrations/` and are
also concatenated into `migrations/all_migrations.sql` (run nightly by
`.github/workflows/crawl-nightly.yml`). Migrations are applied with `psql -f`,
there is no ORM migration runner.

Note: production has drifted from `schema.sql` in the past (missing columns /
tables). Reads go through `to_jsonb(row)->>'col'` where a column may be absent so
a missing column degrades to `null` instead of a 500. See `AGENTS.md` §24 and §41.

## Routes

`src/router.rs` is the single route table (Rust axum, `{param}` capture syntax).
Public paths (no JWT required) are listed in `src/common/auth.rs::PUBLIC_PATHS`.
