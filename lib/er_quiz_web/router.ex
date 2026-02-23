defmodule ErQuizWeb.Router do
  use ErQuizWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {ErQuizWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :authenticated do
    plug ErQuizWeb.Plugs.RequireAuth
  end

  pipeline :superadmin do
    plug ErQuizWeb.Plugs.RequireSuperadmin
  end

  forward("/health", ErQuizWeb.Health.Router)
  forward("/metrics", ErQuizWeb.Metrics.Router)

  # Public API endpoints
  scope "/api", ErQuizWeb do
    pipe_through :api
  end

  # Authenticated API endpoints
  scope "/api", ErQuizWeb do
    pipe_through [:api, :authenticated]

    resources "/quizzes", QuizController, only: [:index, :show, :create, :update, :delete] do
      resources "/questions", QuestionController, only: [:index, :show, :create, :update, :delete]
    end

    post "/quizzes/:quiz_id/room", RoomController, :create
  end

  # Admin login/logout (unauthenticated)
  scope "/admin", ErQuizWeb.Admin do
    pipe_through :browser

    get "/login", SessionController, :new
    post "/session", SessionController, :create
    delete "/session", SessionController, :delete
  end

  # Admin LiveView (authenticated via session)
  scope "/admin" do
    pipe_through :browser

    live_session :admin,
      on_mount: [ErQuizWeb.Live.AuthHook] do
      live "/", ErQuizWeb.Admin.DashboardLive, :index
      live "/quizzes/:id", ErQuizWeb.Admin.QuizLive, :detail
      live "/quizzes/:id/questions", ErQuizWeb.Admin.QuizLive, :questions
      live "/rooms/:room_id", ErQuizWeb.RoomLive
    end
  end

  # Public pages (player join + room display)
  scope "/" do
    pipe_through :browser

    live_session :player do
      live "/play/:room_id", ErQuizWeb.Play.RoomLive
    end

    live_session :display do
      live "/rooms/:room_id", ErQuizWeb.Display.RoomLive
    end
  end

  # Superadmin API endpoints
  scope "/api/admin", ErQuizWeb.Admin do
    pipe_through [:api, :authenticated, :superadmin]

    resources "/users", UserController, only: [:index, :show, :delete]
  end
end
