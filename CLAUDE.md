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
- **`lib/er_quiz/quizzes/question.ex`** — Question schema (text, type, position, has_many answers, belongs_to quiz). Type field for future question types (default: "multiple_choice"). Validates 2–6 answers for multiple choice.
- **`lib/er_quiz/quizzes/answer.ex`** — Answer schema (text, is_correct, position, belongs_to question)
- **`lib/er_quiz_web/controllers/quiz_controller.ex`** — Quiz CRUD controller (authenticated)
- **`lib/er_quiz_web/controllers/question_controller.ex`** — Question CRUD controller, nested under quiz (`/api/quizzes/:quiz_id/questions`)
- **`lib/er_quiz_web/plugs/`** — Router plugs (RequireAuth for JWT, RequireSuperadmin for admin access)
- **`lib/er_quiz_web/controllers/admin/`** — Superadmin controllers (user management)
- **`lib/er_quiz_web/router.ex`** — Main router, forwards to domain-specific sub-routers
- **`lib/er_quiz_web/health/`** — Health check domain (checks + router → `/health`)
- **`lib/er_quiz_web/metrics/`** — Metrics domain (router → `/metrics`)

OTP supervision tree: Telemetry → Repo → TelemetryUI → FirebaseKeyStore (if enabled) → DNSCluster → PubSub → Endpoint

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
- Tests mirror source structure; use `ErQuiz.DataCase` for DB tests and `ErQuizWeb.ConnCase` for HTTP tests
- Test DB uses Ecto SQL Sandbox for async test isolation
- Code formatting rules import Phoenix, Ecto, and Ecto.Migration formatters

## Authentication

Firebase JWT authentication. Frontend sends `Authorization: Bearer <firebase_id_token>`. Backend verifies tokens against Firebase public keys (RS256). Keys are cached in ETS via `ErQuiz.Auth.FirebaseKeyStore` GenServer, auto-refreshed based on Cache-Control max-age.

- `ErQuiz.Auth.Token.verify/1` — validates signature, iss, aud, exp, sub claims
- `ErQuizWeb.Plugs.RequireAuth` — extracts Bearer token, verifies, upserts user, assigns `:current_user`
- `ErQuiz.Accounts.find_or_create_from_firebase/1` — upserts local user record from JWT claims

Required env vars: `FIREBASE_PROJECT_ID` (required in prod, defaults in dev/test), `SUPERADMIN_UIDS` (comma-separated Firebase UIDs). See `.env.template`.

**Testing:** Token verification is mocked via `ErQuiz.Auth.TokenMock`. Use `authenticate(conn)` in ConnCase tests to simulate authenticated requests, `authenticate_superadmin(conn)` for superadmin requests.

## Superadmin

Superadmins are identified by Firebase UID via the `SUPERADMIN_UIDS` env variable (comma-separated). When a user authenticates, `find_or_create_from_firebase/1` checks the UID against the configured list and assigns the `:superadmin` role.

- **Routes:** `/api/admin/*` — protected by `:authenticated` + `:superadmin` pipelines
- **`/api/admin/users`** — list, show, delete users (admin UserController)
- **`ErQuizWeb.Plugs.RequireSuperadmin`** — checks `current_user.role == :superadmin`, returns 403 if not
- **`User.superadmin?/1`** — pattern-match helper to check role
- Test config sets `superadmin_uids: ["firebase-superadmin-uid"]`; use `authenticate_superadmin(conn)` helper

## Testing

- **ExUnit** as test framework, **ExCoveralls** for coverage (`mix coveralls.html` for HTML report)
- **ExMachina** for test factories — define factories in `test/support/factory.ex` (`ErQuiz.Factory`)
- `ErQuiz.Factory` is auto-imported in both `DataCase` and `ConnCase`
- Use `insert/1`, `build/1`, `params_for/1` etc. from ExMachina in tests
- Use `authenticate(conn)` helper in ConnCase tests to add valid auth headers

## Static Analysis

**Credo** (`.credo.exs`) — strict mode with plugins:
- **credo_envvar** — warns about compile-time environment variables
- **credo_naming** — module naming conventions (controllers dirs excluded from filename check)
- **excellent_migrations** — migration safety checks
- **Readability.Specs** enabled — flags missing `@spec` on public functions

**Dialyzer** via dialyxir — type checking with PLT cached in `priv/plts/` (gitignored). Flags: `error_handling`, `unknown`, `unmatched_returns`, `underspecs`.

## Health Check

`GET /health` returns JSON health status via PlugCheckup. Checks defined in `lib/er_quiz_web/health/checks.ex`, routed via `lib/er_quiz_web/health/router.ex`. Add new checks to `ErQuizWeb.Health.Checks` and register them in `ErQuizWeb.Health.Router`.

## Metrics Dashboard

TelemetryUI dashboard at `/metrics` tracks Phoenix request counts/durations, DB query times, and VM memory. Configuration lives in `lib/er_quiz/application.ex`. Disabled in test environment.

## Bruno API Collection

Bruno collection lives in `ErQuiz/` at the project root. **Every time an endpoint is added or updated, the corresponding `.bru` file must be created or updated.**

- `ErQuiz/bruno.json` — collection manifest
- `ErQuiz/environments/Local.bru` — local dev environment (`baseUrl`, `token`, `adminToken` vars)
- Requests organized by domain folders mirroring the API structure:
  - `ErQuiz/Health/` — health check requests
  - `ErQuiz/Quizzes/` — quiz CRUD requests (authenticated)
  - `ErQuiz/Quizzes/Questions/` — question CRUD requests with nested answers (authenticated)
  - `ErQuiz/Admin/Users/` — superadmin user management requests
- Authenticated endpoints use `{{token}}` header; superadmin endpoints use `{{adminToken}}`
- Path parameters use Bruno's `:param` syntax with `params:path` block

## Database

- Dev: `er_quiz_dev` on localhost (postgres/postgres), Dockerized via `docker-compose.yml`
- Test: `er_quiz_test#{partition}` with SQL Sandbox
- Production: configured via `DATABASE_URL` env var
