defmodule ErQuizWeb.Metrics.Router do
  use ErQuizWeb, :router

  scope "/" do
    get("/", TelemetryUI.Web, [], assigns: %{telemetry_ui_allowed: true})
  end
end
