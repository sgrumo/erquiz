defmodule ErQuiz.Repo do
  use Ecto.Repo,
    otp_app: :er_quiz,
    adapter: Ecto.Adapters.Postgres
end
