# Phoenix 1.8 Boilerplate — Architecture & Style Guide

Extracted from a production Phoenix project. Use as a starting reference for new projects.

---

## Stack

- **Elixir** ~> 1.19, **Phoenix** ~> 1.8 (JSON API + LiveView)
- **Ecto** with PostgreSQL (binary UUIDs, UTC datetime timestamps)
- **Bandit** as HTTP server
- **esbuild** for JS/CSS asset bundling (no Node.js/webpack)
- **Jason** for JSON encoding

## Project Structure

```
lib/
  app_name/              # Core business logic (contexts, schemas, domain)
    application.ex       # OTP supervision tree
    repo.ex              # Ecto Repo
    errors.ex            # Shared error type definitions
    accounts.ex          # Example context
    accounts/
      user.ex            # Ecto schema
    quizzes.ex           # Context with CRUD operations
    quizzes/
      quiz.ex
      question.ex
  app_name_web/          # Web layer only
    endpoint.ex
    router.ex
    controllers/
    channels/
    live/                # LiveView modules, organized by role/feature
    components/          # Phoenix components
    plugs/               # Router plugs (auth, authorization)

test/
  support/
    data_case.ex         # DB test case (Ecto sandbox)
    conn_case.ex         # HTTP test case
    channel_case.ex      # Channel test case
    factory.ex           # ExMachina factory definitions
  app_name/              # Mirrors lib/app_name/ structure
  app_name_web/          # Mirrors lib/app_name_web/ structure
```

## Context Pattern

Strict separation between core (`lib/app_name/`) and web (`lib/app_name_web/`). Controllers never touch Repo directly — all DB access goes through context modules.

### Shared Error Types

Define a centralized `Errors` module with typed error tuples. All contexts return these, and the web layer maps them to HTTP status codes:

```elixir
defmodule AppName.Errors do
  @type reason ::
          :bad_request
          | :unauthorized
          | :forbidden
          | :not_found
          | :conflict
          | :unprocessable_entity
          | :internal_server_error

  @type t :: {:error, reason()}
  @type t(details) :: {:error, reason(), details}
end
```

### Context Function Signatures

All public context functions return `{:ok, result} | AppName.Errors.t()`:

```elixir
@spec create_quiz(User.t(), map()) ::
        {:ok, Quiz.t()} | AppName.Errors.t() | AppName.Errors.t(map())
def create_quiz(%User{id: user_id}, attrs) do
  %Quiz{user_id: user_id}
  |> Quiz.changeset(attrs)
  |> Repo.insert()
  |> handle_changeset_error()
end
```

Changeset validation errors are converted to `{:error, :unprocessable_entity, errors_map}` with field-level messages.

### Fallback Controller

A single `FallbackController` maps error tuples to HTTP responses:

```elixir
defmodule AppNameWeb.FallbackController do
  use AppNameWeb, :controller

  @status_map %{
    bad_request: 400,
    unauthorized: 401,
    forbidden: 403,
    not_found: 404,
    conflict: 409,
    unprocessable_entity: 422,
    internal_server_error: 500
  }

  def call(conn, {:error, reason}) when is_map_key(@status_map, reason) do
    status = Map.fetch!(@status_map, reason)
    conn |> put_status(status) |> put_view(json: AppNameWeb.ErrorJSON) |> render("#{status}.json")
  end

  def call(conn, {:error, reason, message}) when is_map_key(@status_map, reason) do
    status = Map.fetch!(@status_map, reason)
    conn |> put_status(status) |> json(%{errors: %{detail: message}})
  end
end
```

Controllers use `action_fallback AppNameWeb.FallbackController` and return error tuples directly.

## Web Module Dispatch

The `AppNameWeb` module defines quoted blocks for each component type. Two controller types:

- `:controller` — JSON-only (`formats: [:json]`)
- `:html_controller` — HTML + JSON (`formats: [:html, :json]`), used for admin/session controllers

```elixir
def controller do
  quote do
    use Phoenix.Controller, formats: [:json]
    import Plug.Conn
    use Gettext, backend: AppNameWeb.Gettext
    unquote(verified_routes())
  end
end

def html_controller do
  quote do
    use Phoenix.Controller, formats: [:html, :json]
    import Plug.Conn
    use Gettext, backend: AppNameWeb.Gettext
    unquote(verified_routes())
  end
end
```

## Router Organization

- **Pipelines:** `:api`, `:browser`, `:authenticated`, `:superadmin` (each a plug)
- **Domain sub-routers:** Health, metrics forwarded to their own routers
- **Scope layering:** Public API → Authenticated API → Admin (browser + LiveView session auth) → Superadmin API
- **LiveView sessions:** Separate `live_session` blocks per auth boundary (`:admin` with `on_mount` auth hook, `:player` public, `:display` public)
- JSON API responses always wrapped: `%{data: ...}`

```elixir
forward("/health", AppNameWeb.Health.Router)
forward("/metrics", AppNameWeb.Metrics.Router)

scope "/api" do
  pipe_through :api
  # Public endpoints
end

scope "/api" do
  pipe_through [:api, :authenticated]
  # Protected endpoints
end

scope "/admin" do
  pipe_through :browser
  live_session :admin, on_mount: [AppNameWeb.Live.AuthHook] do
    # Admin LiveViews
  end
end
```

## Authentication Pattern

Swappable token verification via config:

```elixir
# config/config.exs
config :app_name, token_verifier: AppName.Auth.Token

# config/test.exs
config :app_name, token_verifier: AppName.Auth.TokenMock
```

Auth plug reads config at runtime, enabling mock injection in tests without Mox overhead.

### LiveView Auth

## Accessibility Requirements

Every new component and screen must comply with these rules. Non-compliance will cause App Store / Play Store rejection.

### Screen Reader Support (VoiceOver / TalkBack)
- Every `Pressable` must have `accessibilityRole` and `accessibilityLabel`. Icon-only buttons must always have a label (e.g. `accessibilityLabel="Torna indietro"`).
- `Button` component already includes `accessibilityRole="button"` and `accessibilityState={{ disabled }}` — no extra work needed when using it.
- `Toggle`: use `accessibilityLabel` prop to describe what it controls.
- `RadioCard`: automatically sets `accessibilityRole="radio"` and `accessibilityState={{ selected }}`.
- `SegmentedControl`: automatically sets `accessibilityRole="tab"` on each segment.
- `TextInput`: automatically reads `label` prop as `accessibilityLabel`. Password toggle is labeled.
- `ListItem`: automatically composes an `accessibilityLabel` from title, subtitle, and unread state.
- `Image` components with meaningful content must have `accessibilityLabel`. Decorative images can omit it.
- Screen/section titles must use `accessibilityRole="header"` on the `Text` element.
- Modal content containers must use `accessibilityRole="alert"` (error dialogs) or label close buttons with `accessibilityLabel="Chiudi"`.
- Error messages must use `accessibilityLiveRegion="polite"` so screen readers announce them.
- Use `aria-invalid={!!error}` on `TextInput` when validation fails (not `accessibilityState={{ error }}`).

### Touch Targets
- Minimum **44x44 pt** for all interactive elements (iOS requirement). Android recommends 48dp.
- If the visual element is smaller (e.g. an icon), use padding or `hitSlop` to reach the minimum.

### Color Contrast (WCAG 2.2 AA)
- Normal text on background: **4.5:1** minimum contrast ratio.
- Large text (18pt+ or 14pt+ bold) and UI components: **3:1** minimum.
- Use `colors.textSecondary` (`#8A8A8A`) for secondary text — do not use lower-contrast grays.
- Never hardcode gray values. Always use theme tokens from `src/lib/ui/theme.ts`.

### Font Sizes
- Minimum font size: **10pt**. Prefer 12pt+ for body content.
- Do not set `allowFontScaling={false}` unless absolutely necessary (e.g. fixed-size badge).
- Use `maxFontSizeMultiplier={1.5}` on constrained layouts (tab bar, badges, counters) to prevent overflow.

### Color-Only Indicators
- Never rely solely on color to convey meaning (e.g. win/loss, unread state). Always pair with text, icon, or shape.

Session-based: login controller verifies token and stores in session. `on_mount` hook reads session and assigns `:current_user`. Separate from API JWT auth.

## Database Conventions

- **Binary UUIDs** as primary keys (`binary_id: true` in generators)
- **UTC datetime** timestamps
- Dev DB Dockerized via `docker-compose.yml`
- Test DB uses Ecto SQL Sandbox for async isolation
- Migration safety checked by `excellent_migrations` Credo plugin

## OTP Supervision Tree

Flat `one_for_one` strategy:

```
Telemetry → Repo → TelemetryUI → [conditional services] → DNSCluster → PubSub → Registry → DynamicSupervisor → Endpoint
```

For real-time features: Registry (named process lookup) + DynamicSupervisor (process lifecycle) + PubSub (broadcast). GenServer per-session with state machine phases.

## Static Analysis & Type Safety

### Credo (strict mode)

Key enabled rules:
- `Readability.Specs` — every public function must have `@spec`
- `CredoEnvvar` — no compile-time env var access
- `CredoNaming` — ban vague module names (Manager, Helper, Utils, Fetcher, Builder, Serializer)
- `ExcellentMigrations` — migration safety checks
- `AliasUsage` — require aliases when nested > 1 and called > 2 times
- `ABCSize` max 40 — keeps functions small
- `MaxLineLength` 200 — generous but bounded
- `ModuleDoc` disabled — don't require `@moduledoc` everywhere

### Dialyzer

Flags: `error_handling`, `unknown`, `unmatched_returns`, `underspecs`. PLT cached in `priv/plts/` (gitignored). Combined with typed error tuples, Dialyzer enforces that only declared error reasons flow through the system.

## Testing

- **ExUnit** with **ExCoveralls** for coverage
- **ExMachina** for factories (`test/support/factory.ex`)
- Factory auto-imported in both `DataCase` and `ConnCase`
- Auth helpers in `ConnCase`: `authenticate(conn)`, `authenticate_superadmin(conn)`
- Test cases: `DataCase` (DB), `ConnCase` (HTTP), `ChannelCase` (WebSocket)
- Tests mirror source directory structure

## Observability

- **Health check:** `GET /health` via `plug_checkup`, domain-isolated in `health/` subdirectory
- **Metrics dashboard:** `telemetry_ui` at `/metrics` — request counts/durations, DB query times, VM memory. Disabled in test.
- **Telemetry events:** Custom events via `:telemetry.execute/3` for domain-specific metrics

## Asset Pipeline

esbuild bundles `assets/js/app.js` → `priv/static/assets/app.js`. LiveView hooks defined in JS and passed to LiveSocket. No Node.js runtime needed.

## CORS

Enabled via `Corsica` plug in `endpoint.ex`. Configure allowed origins per environment.

## Makefile

Wrap common workflows:

```makefile
up:          # Start infrastructure (Docker)
down:        # Stop infrastructure
dev-api:     # Start infra + setup + dev server
```

## API Documentation

Use Bruno collections (`.bru` files) mirroring API structure. Keep in sync with endpoint changes. Environment variables for auth tokens and base URLs.

## Key Dependencies

| Dependency | Purpose |
|---|---|
| `phoenix` ~> 1.8 | Web framework |
| `phoenix_live_view` ~> 1.0 | Real-time UI |
| `ecto_sql` + `postgrex` | Database |
| `bandit` | HTTP server |
| `jason` | JSON |
| `joken` | JWT verification |
| `corsica` | CORS |
| `plug_checkup` | Health checks |
| `telemetry_ui` | Metrics dashboard |
| `esbuild` | Asset bundling |
| `gettext` | i18n |
| `dns_cluster` | Clustering |
| `credo` + plugins | Static analysis |
| `dialyxir` | Type checking |
| `excoveralls` | Test coverage |
| `ex_machina` | Test factories |
