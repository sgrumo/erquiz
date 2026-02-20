defmodule ErQuizWeb.Router do
  use ErQuizWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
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
  end

  # Superadmin API endpoints
  scope "/api/admin", ErQuizWeb.Admin do
    pipe_through [:api, :authenticated, :superadmin]

    resources "/users", UserController, only: [:index, :show, :delete]
  end
end
