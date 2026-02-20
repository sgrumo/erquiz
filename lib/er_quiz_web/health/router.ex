defmodule ErQuizWeb.Health.Router do
  use ErQuizWeb, :router

  scope "/" do
    forward(
      "/",
      PlugCheckup,
      PlugCheckup.Options.new(
        json_encoder: Jason,
        checks: [
          %PlugCheckup.Check{name: "DB", module: ErQuizWeb.Health.Checks, function: :check_db}
        ]
      )
    )
  end
end
