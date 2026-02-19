# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

ErQuiz is a Phoenix 1.8 JSON API application built with Elixir ~> 1.19, using PostgreSQL and Ecto. HTTP server is Bandit. OTP app name is `:er_quiz`.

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
- **`lib/er_quiz_web/router.ex`** — Main router, forwards to domain-specific sub-routers
- **`lib/er_quiz_web/health/`** — Health check domain (checks + router → `/health`)
- **`lib/er_quiz_web/metrics/`** — Metrics domain (router → `/metrics`)

OTP supervision tree: Telemetry → Repo → TelemetryUI → DNSCluster → PubSub → Endpoint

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
- `ErQuizWeb.FallbackController` maps `ErQuiz.Errors.reason()` atoms to HTTP status codes — use `action_fallback` in controllers
- Tests mirror source structure; use `ErQuiz.DataCase` for DB tests and `ErQuizWeb.ConnCase` for HTTP tests
- Test DB uses Ecto SQL Sandbox for async test isolation
- Code formatting rules import Phoenix, Ecto, and Ecto.Migration formatters

## Testing

- **ExUnit** as test framework, **ExCoveralls** for coverage (`mix coveralls.html` for HTML report)
- **ExMachina** for test factories — define factories in `test/support/factory.ex` (`ErQuiz.Factory`)
- `ErQuiz.Factory` is auto-imported in both `DataCase` and `ConnCase`
- Use `insert/1`, `build/1`, `params_for/1` etc. from ExMachina in tests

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

## Database

- Dev: `er_quiz_dev` on localhost (postgres/postgres), Dockerized via `docker-compose.yml`
- Test: `er_quiz_test#{partition}` with SQL Sandbox
- Production: configured via `DATABASE_URL` env var
