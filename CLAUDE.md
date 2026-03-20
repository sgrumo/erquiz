# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

ErQuiz is a Phoenix 1.8 JSON API application built with Elixir ~> 1.19, using PostgreSQL and Ecto. HTTP server is Bandit. OTP app name is `:er_quiz`. Users create quizzes and participate via a web app, authenticating through Firebase.

## Common Commands

```bash
make up                # Start PostgreSQL via Docker
make down              # Stop PostgreSQL via Docker
make dev-api           # Start infra + setup DB + launch Phoenix dev server
mix setup              # Install deps + create DB + migrate + seed
mix phx.server         # Start dev server on localhost:4000
iex -S mix phx.server  # Start with interactive shell
mix test               # Run all tests
mix test path/to/test.exs          # Run a single test file
mix test path/to/test.exs:42      # Run a specific test by line number
mix coveralls.html     # Run tests with HTML coverage report
mix format             # Format code
mix credo              # Run static analysis (strict mode)
mix dialyzer           # Run Dialyzer type checking (first run builds PLT, slow)
mix assets.build       # Build JS/CSS assets via esbuild
mix assets.deploy      # Build minified + digest for production
mix ecto.migrate       # Run pending migrations
mix ecto.reset         # Drop + recreate + migrate + seed
```

## Architecture

- **`lib/er_quiz/`** — Core business logic and contexts (Ecto schemas, domain logic)
- **`lib/er_quiz_web/`** — Web layer (controllers, router, endpoint, channels)
- **`lib/er_quiz/repo.ex`** — Ecto repo (PostgreSQL, binary UUIDs)
- **`lib/er_quiz/errors.ex`** — Shared error types (`ErQuiz.Errors`), used in `@spec` across all contexts
- **`lib/er_quiz/auth/`** — Firebase JWT authentication (key store, token verification)
- **`lib/er_quiz/accounts.ex`** — User accounts context
- **`lib/er_quiz/accounts/user.ex`** — User schema (firebase_uid, email, name, role)
- **`lib/er_quiz/quizzes.ex`** — Quizzes context (quiz + question CRUD, all scoped to user)
- **`lib/er_quiz/quizzes/quiz.ex`** — Quiz schema (title, description, has_many questions, belongs_to user)
- **`lib/er_quiz/quizzes/question.ex`** — Question schema (text, type, position, duration, has_many answers, belongs_to quiz). Type field for future question types (default: "multiple_choice"). Validates 2–6 answers for multiple choice. Duration: per-question time limit in seconds (default 10, range 1–300).
- **`lib/er_quiz/quizzes/answer.ex`** — Answer schema (text, is_correct, position, belongs_to question)
- **`lib/er_quiz_web/controllers/quiz_controller.ex`** — Quiz CRUD controller (authenticated)
- **`lib/er_quiz_web/controllers/question_controller.ex`** — Question CRUD controller, nested under quiz (`/api/quizzes/:quiz_id/questions`)
- **`lib/er_quiz_web/plugs/`** — Router plugs (RequireAuth for JWT, RequireSuperadmin for admin access)
- **`lib/er_quiz_web/controllers/admin/`** — Superadmin controllers (user management)
- **`lib/er_quiz_web/router.ex`** — Main router, forwards to domain-specific sub-routers
- **`lib/er_quiz_web/health/`** — Health check domain (checks + router → `/health`)
- **`lib/er_quiz_web/metrics/`** — Metrics domain (router → `/metrics`)

- **`lib/er_quiz/rooms.ex`** — Rooms context (open_room, close_room, get_room_state, remove_player, join_player, leave_player, room_exists?, stop_game)
- **`lib/er_quiz/rooms/room_server.ex`** — GenServer per quiz room. State: room_id, quiz_id, pending map, players map, max_players (2–50), banned set, game state (phase, scores, answers, questions, accepting_answers, timer_ref). Players join as pending; admin accepts or bans via LiveView. Game phases: `:lobby` → `:question` → `:reveal` → `:stats` → (next question or `:finished`). Registered via `ErQuiz.Rooms.Registry` with user_id as value. `stop_game/1` resets from any game phase back to lobby — preserves accepted players but resets scores, answers, and questions so the quiz can be restarted. Scoring: +100 correct, -100 wrong, 0 no answer. Timer: per-question countdown (from `question.duration`), `Process.send_after` schedules `:question_timer_expired`, sets `accepting_answers: false` on expiry. Broadcast includes `question_started_at` (ISO8601) and `duration` for client-side countdowns.
- **`lib/er_quiz/rooms/room_supervisor.ex`** — DynamicSupervisor for room GenServer processes
- **`lib/er_quiz_web/controllers/room_controller.ex`** — `POST /api/quizzes/:quiz_id/room` opens a room (authenticated, verifies quiz ownership)
- **`lib/er_quiz_web/channels/room_socket.ex`** — Socket at `/room` (no auth required for players, generates player_id on connect)
- **`lib/er_quiz_web/channels/room_channel.ex`** — Channel `room:{room_id}`. All admin messages removed (admin uses LiveView). Handles game PubSub events as no-ops.
- **`lib/er_quiz_web/qr_code.ex`** — `ErQuizWeb.QRCode` helper, generates QR code SVGs via `eqrcode` library
- **`lib/er_quiz_web/live/room_live.ex`** — Admin LiveView at `/admin/rooms/:room_id`. Lobby: player management (accept/ban) + QR code + "Start Game" button. Game: phase-conditional rendering with admin controls (Reveal Answer → Show Stats → Next Question → Finish). "Stop Game" button available in all game phases — returns to lobby, preserves players, resets scores. Shows question, answer progress, player answers, histogram, time metrics, leaderboard.
- **`lib/er_quiz_web/live/display/room_live.ex`** — Public display LiveView at `/rooms/:room_id` for projecting. Lobby: QR code. Game: mirrors player view with projector-optimized layout — question text, colored answer tiles, reveal with correct highlighted, histogram + time metrics + leaderboard. Subscribes to PubSub.
- **`lib/er_quiz_web/live/play/room_live.ex`** — Public player LiveView at `/play/:room_id`. Join flow: join form → pending → waiting. Game flow: question (answer buttons) → answered (waiting) → reveal (correct/incorrect) → stats (leaderboard) → finished. Calls `leave_player/2` on terminate only during lobby phases.
- **`lib/er_quiz_web/live/admin/dashboard_live.ex`** — Admin dashboard LiveView at `/admin` — lists user's quizzes, inline form to create new quizzes
- **`lib/er_quiz_web/live/admin/quiz_live.ex`** — Admin LiveView with tab navigation: `/admin/quizzes/:id` (`:detail` — quiz info + start quiz), `/admin/quizzes/:id/questions` (`:questions` — add/edit questions). "Start" button opens public display (`/rooms/:room_id`) in a new tab via JS hook (`OpenRoomTab`). Extensible via `live_action`.
- **`lib/er_quiz_web/live/auth_hook.ex`** — LiveView `on_mount` hook for session-based auth (redirects to `/admin/login` on failure)
- **`lib/er_quiz_web/controllers/admin/session_controller.ex`** — Login/logout controller (receives Firebase token, stores in session)
- **`lib/er_quiz_web/controllers/admin/session_html/new.html.heex`** — Login page with email/password and Google Auth via Firebase JS SDK (CDN)
- **`lib/er_quiz_web/components/layouts.ex`** — Layout components for LiveView (root + app templates)

OTP supervision tree: Telemetry → Repo → TelemetryUI → FirebaseKeyStore (if enabled) → DNSCluster → PubSub → Registry (Rooms) → RoomSupervisor → Endpoint

## Naming Convention

- Module prefix: `ErQuiz` (PascalCase with capital Q), e.g. `ErQuiz.Repo`, `ErQuizWeb.Router`
- OTP app atom: `:er_quiz`
- Snake case: `er_quiz` (directories, config keys, telemetry events, database names)
- Credo acronyms configured for `ErQuiz` → `er_quiz` mapping

## Conventions

- Phoenix context pattern: separate `er_quiz/` (core) from `er_quiz_web/` (web)
- JSON API with CORS enabled via Corsica (configured in `endpoint.ex`)
- Gettext backend pattern: `use Gettext.Backend` in definition, `use Gettext, backend:` for usage
- **Every public function and Ecto schema must have `@spec` annotations** — enforced by Credo (`Readability.Specs`) and validated by Dialyzer
- Context functions return `{:ok, result} | ErQuiz.Errors.t()` — Dialyzer enforces only declared error reasons are used
- Changeset validation errors are converted to `{:error, :unprocessable_entity, errors_map}` with field-level messages
- `ErQuizWeb.FallbackController` maps `ErQuiz.Errors.reason()` atoms to HTTP status codes, and `{:error, reason, details}` to detailed JSON errors — use `action_fallback` in controllers
- Controller JSON responses wrap data in `%{data: ...}` structure
- Authenticated API routes use the `:authenticated` pipeline which runs `ErQuizWeb.Plugs.RequireAuth`
- Token verification is swappable via `:token_verifier` config (defaults to `ErQuiz.Auth.Token`, set to `ErQuiz.Auth.TokenMock` in test)
- Tests mirror source structure; use `ErQuiz.DataCase` for DB tests, `ErQuizWeb.ConnCase` for HTTP tests, and `ErQuizWeb.ChannelCase` for channel tests
- Test DB uses Ecto SQL Sandbox for async test isolation
- Code formatting rules import Phoenix, Ecto, and Ecto.Migration formatters

## Authentication

Firebase JWT authentication. Frontend sends `Authorization: Bearer <firebase_id_token>`. Backend verifies tokens against Firebase public keys (RS256). Keys are cached in ETS via `ErQuiz.Auth.FirebaseKeyStore` GenServer, auto-refreshed based on Cache-Control max-age.

- `ErQuiz.Auth.Token.verify/1` — validates signature, iss, aud, exp, sub claims
- `ErQuizWeb.Plugs.RequireAuth` — extracts Bearer token, verifies, upserts user, assigns `:current_user`
- `ErQuiz.Accounts.find_or_create_from_firebase/1` — upserts local user record from JWT claims

Required env vars: `FIREBASE_PROJECT_ID` (required in prod, defaults in dev/test), `FIREBASE_API_KEY` (Firebase Web API key, required in prod), `SUPERADMIN_UIDS` (comma-separated Firebase UIDs). See `.env.template`.

**Testing:** Token verification is mocked via `ErQuiz.Auth.TokenMock`. Use `authenticate(conn)` in ConnCase tests to simulate authenticated requests, `authenticate_superadmin(conn)` for superadmin requests.

## Superadmin

Superadmins are identified by Firebase UID via the `SUPERADMIN_UIDS` env variable (comma-separated). When a user authenticates, `find_or_create_from_firebase/1` checks the UID against the configured list and assigns the `:superadmin` role.

- **Routes:** `/api/admin/*` — protected by `:authenticated` + `:superadmin` pipelines
- **`/api/admin/users`** — list, show, delete users (admin UserController)
- **`ErQuizWeb.Plugs.RequireSuperadmin`** — checks `current_user.role == :superadmin`, returns 403 if not
- **`User.superadmin?/1`** — pattern-match helper to check role
- Test config sets `superadmin_uids: ["firebase-superadmin-uid"]`; use `authenticate_superadmin(conn)` helper

## Quiz Rooms

Quiz rooms are real-time sessions where players join via WebSocket channels. Each room is an independent GenServer process managed by a DynamicSupervisor.

**Architecture:** REST `POST /api/quizzes/:quiz_id/room` → DynamicSupervisor starts RoomServer → Players join via LiveView at `/play/:room_id` or Channel `room:{room_id}` → Admin monitors via LiveView `/admin/rooms/:room_id` → "Start" button opens public display at `/rooms/:room_id` in new tab (QR code only, for projecting to players)

- **Opening a room:** Authenticated quiz owner calls `POST /api/quizzes/:quiz_id/room` with `max_players` (2–50, default 10). Returns `room_id`. **Limit: 1 active room per user** — returns `:room_already_active` if user already has a running room. `Rooms.find_active_room/1` checks via Registry.
- **Admin manages via LiveView** at `/admin/rooms/:room_id` — no player-based admin. Admin accepts/bans pending players, controls game flow.
- **Channel messages:** All admin channel messages removed; admin manages via LiveView. Channel only handles join/leave and state broadcasts.
- **PubSub:** Room state changes broadcast to `room:{room_id}` topic. Events: `{:room_state_updated, state}`, `{:player_accepted, player_id}`, `{:player_banned, player_id}`, `{:game_state_updated, data}`, `{:answer_count_updated, count}`, `{:answer_acknowledged, player_id}`, `{:timer_expired, %{}}`, `{:game_stopped, %{}}`.
- **Game flow:** Admin controls: `start_game` → `reveal_answer` → `show_stats` → `next_question` (loop) → `:finished`. Admin can `stop_game` from any game phase to return to lobby (players kept, scores reset). Players submit answers via `submit_answer/3` during `:question` phase only (while `accepting_answers` is true). A per-question timer runs for `question.duration` seconds; when it expires, `accepting_answers` is set to false and `{:timer_expired, %{}}` is broadcast — late answers get `:time_expired` error. Admin still manually clicks "Reveal Answer". Timer is cancelled on reveal. Lobby operations (join/accept/ban) blocked during game with `:game_in_progress`.
- **Scoring:** Correct answer = +100, wrong answer = -100, no answer = 0. Cumulative across questions (scores can be negative).
- **Game broadcast payload:** Phase-appropriate data — question with `duration` (answers without `is_correct` until reveal), `question_started_at` (ISO8601) and `accepting_answers` flag in base payload, player_answers (after reveal), answer_distribution + time_metrics + leaderboard (after stats). Clients use `question_started_at` + `duration` for JS-driven countdowns via `CountdownTimer` hook.
- **Telemetry:** Room join/leave events emitted via `:telemetry.execute/3` at `[:er_quiz, :rooms, :join]` and `[:er_quiz, :rooms, :leave]`.
- **Players don't need authentication** — they join via `/play/:room_id` (LiveView with team name form) or connect via the `/room` socket with an optional `name` param.
- **Player join flow:** Scan QR code / visit URL → enter team name → `Rooms.join_player/2` (pending) → waiting for admin approval → admin accepts → waiting for quiz to start → game phases (question → answered → reveal → stats → next...) → finished. Cleanup via `Rooms.leave_player/2` on disconnect (lobby phases only).

## Admin Interface

LiveView-based admin web interface at `/admin`. Uses Firebase client-side auth via JS SDK (loaded from CDN on login page).

**Auth flow:** `GET /admin/login` → Firebase JS SDK authenticates user → JS POSTs idToken to `POST /admin/session` → `SessionController` verifies token and stores in session → redirects to `/admin` → `AuthHook` reads `session["auth_token"]` and assigns `:current_user`.

- **Login:** `/admin/login` — email/password sign-in/sign-up + Google Auth. Firebase JS SDK v11 loaded from CDN.
- **Dashboard:** `/admin` — landing page (LiveView, authenticated via `AuthHook`)
- **Room Monitor:** `/admin/rooms/:room_id` — real-time room player monitoring with QR code for player join URL
- **Sign out:** `DELETE /admin/session` via form POST with `_method=delete`
- **Two controller types:** API controllers use `use ErQuizWeb, :controller` (JSON-only), admin HTML controllers use `use ErQuizWeb, :html_controller` (HTML+JSON)
- **Browser pipeline:** `:browser` pipeline includes session, CSRF, live flash, root layout
- **Asset pipeline:** esbuild bundles `assets/js/app.js` → `priv/static/assets/app.js` (includes LiveSocket setup + CSS + LiveView hooks)
- **JS Hooks:** `OpenRoomTab` — listens for `open_room_tab` push event and opens URL in new browser tab. `CountdownTimer` — JS-driven countdown using `data-started-at` (ISO8601) and `data-duration` attributes; updates `[data-countdown-display]` element every 250ms, turns red at 5s remaining. Hooks passed to LiveSocket via `hooks: Hooks`.

Required env vars: `FIREBASE_API_KEY` (Firebase Web API key). See `.env.template`.

## Testing

- **ExUnit** as test framework, **ExCoveralls** for coverage (`mix coveralls.html` for HTML report)
- **ExMachina** for test factories — define factories in `test/support/factory.ex` (`ErQuiz.Factory`)
- `ErQuiz.Factory` is auto-imported in both `DataCase` and `ConnCase`
- Use `insert/1`, `build/1`, `params_for/1` etc. from ExMachina in tests
- Use `authenticate(conn)` helper in ConnCase tests to add valid auth headers

## Static Analysis

**Credo** (`.credo.exs`) — strict mode with plugins:
- **credo_envvar** — warns about compile-time environment variables
- **credo_naming** — module naming conventions (controllers, live, components dirs excluded from filename check)
- **excellent_migrations** — migration safety checks
- **Readability.Specs** enabled — flags missing `@spec` on public functions

**Dialyzer** via dialyxir — type checking with PLT cached in `priv/plts/` (gitignored). Flags: `error_handling`, `unknown`, `unmatched_returns`, `underspecs`.

## Health Check

`GET /health` returns JSON health status via PlugCheckup. Checks defined in `lib/er_quiz_web/health/checks.ex`, routed via `lib/er_quiz_web/health/router.ex`. Add new checks to `ErQuizWeb.Health.Checks` and register them in `ErQuizWeb.Health.Router`.

## Metrics Dashboard

TelemetryUI dashboard at `/metrics` tracks Phoenix request counts/durations, DB query times, room join/leave counts, and VM memory. Configuration lives in `lib/er_quiz/application.ex`. Disabled in test environment.

## Bruno API Collection

Bruno collection lives in `ErQuiz/` at the project root. **Every time an endpoint is added or updated, the corresponding `.bru` file must be created or updated.**

- `ErQuiz/bruno.json` — collection manifest
- `ErQuiz/environments/Local.bru` — local dev environment (`baseUrl`, `token`, `adminToken` vars)
- Requests organized by domain folders mirroring the API structure:
  - `ErQuiz/Health/` — health check requests
  - `ErQuiz/Quizzes/` — quiz CRUD requests (authenticated)
  - `ErQuiz/Quizzes/Questions/` — question CRUD requests with nested answers (authenticated)
  - `ErQuiz/Rooms/` — room management requests (authenticated)
  - `ErQuiz/Admin/Users/` — superadmin user management requests
- Authenticated endpoints use `{{token}}` header; superadmin endpoints use `{{adminToken}}`
- Path parameters use Bruno's `:param` syntax with `params:path` block

## Database

- Dev: `er_quiz_dev` on localhost (postgres/postgres), Dockerized via `docker-compose.yml`
- Test: `er_quiz_test#{partition}` with SQL Sandbox
- Production: configured via `DATABASE_URL` env var
