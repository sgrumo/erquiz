defmodule ErQuizWeb.Health.Checks do
  @moduledoc false

  @spec check_db() :: :ok | {:error, String.t()}
  def check_db do
    ErQuiz.Repo.query!("SELECT 1")
    :ok
  rescue
    _ -> {:error, "database is not available"}
  end
end
