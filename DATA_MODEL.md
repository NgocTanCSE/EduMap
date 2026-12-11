# Data model — what is seeded, what is written at runtime, what is reserved

Production is Postgres (Supabase); the schema is `backend/src/database/schema.sql`.
This note exists so a reviewer does not read "table exists but has 0 rows" as a
bug. Every table is in exactly one category below.

- **Written at runtime** — a Rust module / crawler / ai-service inserts into it
  (includes tables written only when a user acts: bookmarks, registrations, …).
- **Seeded** — curated real Vietnamese data or generated reference rows.
- **Reserved** — the table is part of the design but no code writes it yet. It is
  kept (not dropped) so the feature can be turned on without a migration; the API
  surface that would use it is likewise kept reservable (see `CONSTRAINTS.md`).

## Runtime writes

Users, sessions, content people create, and everything the AI modules store:

`users`, `user_preferences`, `user_files`, `notifications`, `posts`, `comments`,
`post_likes`, `bookmarks`, `query_logs` *(see note)*, `map_points`, `locations`,
`pins`, `pin_comments`, `pin_likes`, `scholarships`, `scholarship_applications`,
`events`, `event_registrations`, `hackathons`, `hackathon_teams`,
`hackathon_team_invites`, `internships`, `internship_applications`, `jobs`,
`job_applications`, `user_skills`, `user_careers`, `career_paths`,
`learning_materials`, `material_ratings`, `learning_spots`, `learning_communities`,
`learning_community_members`, `surveys`, `survey_responses`, `donation_campaigns`,
`donations`, `volunteer_activities`, `green_challenges`,
`green_challenge_activities`, `summer_campaigns`, `summer_registrations`,
`resource_requests`, `resources`, `resource_matches`, `sponsor_needs`,
`sponsor_profiles`, `business_profiles`, `products`, `business_services`,
`reviews`, `cart_items`, `orders`, `order_items`, `business_transactions`,
`user_certificates`, `certificate_templates`, `user_badges`, `user_points`,
`badges`, `achievements`, `groups`, `group_members`, `hs_connections`,
`hs_connection_requests`, `mentors`, `mentor_availabilities`, `bookings`,
`international_programs`, `alumni`, `opportunities`, `opportunity_applications`,
`opportunity_team_members`, `flood_zones`, `ai_conversations`, `chat_histories`,
`user_events`, `audit_logs`, `crawl_history`, `password_reset_tokens`,
`kg_nodes`, `kg_edges`, `kg_extraction_review` *(created by ai-service)*,
`stem_labs`, `stem_lab_bookings`.

## Seeded (curated real data / reference rows)

`location_categories` (map taxonomy), `badges` + `achievements` (gamification
catalogue), 100 demo **login accounts** on `@edumap.vn` (admin is the host login),
and the curated content in `scripts/real_vn_data.py` (scholarships, events,
hackathons, internships, opportunities, career paths, STEM labs, green/summer
campaigns, donation campaigns, learning materials, groups, comment threads,
mentors, turoal availabilities) plus the OSM/OpenLibrary/RSS crawler output.

## Reserved (no writer yet — kept on purpose)

These 18 tables exist so the corresponding feature can be enabled without a
schema migration. They are intentionally empty; none of them is referenced by a
live read path in a way that breaks (reads tolerate empty results).

| table | why it is reserved |
|---|---|
| `organizations` | Company/university registry for internships. The frontend already falls back to "Doanh nghiệp đối tác" when `company_id` has no join row. A real org directory is a future feature; `business_profiles` covers self-serve businesses meanwhile. |
| `admin_stats` | Pre-aggregated dashboard counters. `/api/admin/analytics` computes live instead. Reserved if the live query ever gets too slow. |
| `ai_messages` | Normalised per-message AI store. `chat_histories`/`ai_conversations` already hold the conversation; `ai_messages` is for a future message-level table. |
| `chat_messages` | Legacy name for the same idea as `chat_histories`; kept for schema compatibility. |
| `certificates` | Issued-certificate identity table. `user_certificates` is the live one; `certificates` reserved for a public verification ledger. |
| `educational_points` | Alternate POI table (entity-era). `map_points` + `locations` are live; this stays for a possible migration off the split. |
| `mentor_relationships` | Long-lived mentor↔student pairing. Sessions already live in `bookings`; relationships reserved for a "my mentor" feature. |
| `mentor_sessions` | Legacy session table superseded by `bookings`. |
| `support_tickets` | In-app support inbox. No UI yet; reserved so a report/contact form can write somewhere real instead of a mailto. |
| `traffic_segments` | Real-time traffic from a paid provider. `RoutingPanel` uses an hour-of-day estimate instead; this holds provider segments if a key is ever added. |
| `university_counseling` | Counselling-appointment feature (not started). |
| `user_learning_history` | Per-material view history for recommendations. `bookmarks` covers explicit saves; history reserved for implicit signals. |
| `user_management` | Legacy admin scoping table superseded by `users.role`. |
| `volunteer_hours` | Aggregated volunteer hours per user. `/volunteer` computes from `volunteer_activities` live; this is a denormalised cache if needed. |
| `wifi_connections` | Speed-test submissions per hotspot. `locations.rating_*` holds the live aggregate; this reserves per-connection rows for analytics. |
| `wifi_locations` | Legacy wifi table superseded by `locations` with `category_id = 6`. |
| `query_logs` | **Now written** by `ai-service/services/query_log.py` (Idea #17). Listed here only until the nightly crawl populates it; after one chat turn on a deployed host it has rows. |

> If a reserved table is ever dropped in favour of its live counterpart, update
> this table in the same commit so the two don't drift.
