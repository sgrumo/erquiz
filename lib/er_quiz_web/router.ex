defmodule ErQuizWeb.Router do
  use ErQuizWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
  end

  forward("/health", ErQuizWeb.Health.Router)
  forward("/metrics", ErQuizWeb.Metrics.Router)

  scope "/api", ErQuizWeb do
    pipe_through :api
  end
end
