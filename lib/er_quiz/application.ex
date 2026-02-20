defmodule ErQuiz.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children =
      [
        ErQuizWeb.Telemetry,
        ErQuiz.Repo,
        {TelemetryUI, telemetry_ui_config()}
      ] ++
        maybe_firebase_key_store() ++
        [
          {DNSCluster, query: Application.get_env(:er_quiz, :dns_cluster_query) || :ignore},
          {Phoenix.PubSub, name: ErQuiz.PubSub},
          {Registry, keys: :unique, name: ErQuiz.Rooms.Registry},
          ErQuiz.Rooms.RoomSupervisor,
          ErQuizWeb.Endpoint
        ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: ErQuiz.Supervisor]
    Supervisor.start_link(children, opts)
  end

  defp maybe_firebase_key_store do
    if Application.get_env(:er_quiz, :firebase_key_store_enabled, true) do
      [ErQuiz.Auth.FirebaseKeyStore]
    else
      []
    end
  end

  defp telemetry_ui_config do
    import TelemetryUI.Metrics

    [
      metrics: [
        # Phoenix Metrics
        counter("phoenix.router_dispatch.stop.duration",
          description: "Number of requests",
          unit: {:native, :millisecond},
          ui_options: [unit: " requests"]
        ),
        value_over_time("phoenix.router_dispatch.stop.duration",
          description: "Request duration over time",
          unit: {:native, :millisecond},
          ui_options: [unit: " ms"]
        ),
        distribution("phoenix.router_dispatch.stop.duration",
          description: "Request duration distribution",
          unit: {:native, :millisecond},
          reporter_options: [buckets: [0, 100, 500, 2000]]
        ),

        # Database Metrics
        value_over_time("er_quiz.repo.query.total_time",
          description: "DB query time",
          unit: {:native, :millisecond},
          ui_options: [unit: " ms"]
        ),
        distribution("er_quiz.repo.query.total_time",
          description: "DB query time distribution",
          unit: {:native, :millisecond},
          reporter_options: [buckets: [0, 50, 100, 500, 1000]]
        ),

        # Room Metrics
        counter("er_quiz.rooms.join.count",
          description: "Room joins",
          ui_options: [unit: " joins"]
        ),
        counter("er_quiz.rooms.leave.count",
          description: "Room leaves",
          ui_options: [unit: " leaves"]
        ),

        # VM Metrics
        value_over_time("vm.memory.total",
          description: "Total VM memory",
          unit: {:byte, :megabyte},
          ui_options: [unit: " MB"]
        )
      ],
      backend: %TelemetryUI.Backend.EctoPostgres{
        repo: ErQuiz.Repo,
        pruner_threshold: [months: -1],
        pruner_interval_ms: 84_000,
        max_buffer_size: 10_000,
        flush_interval_ms: 10_000
      }
    ]
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    ErQuizWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
