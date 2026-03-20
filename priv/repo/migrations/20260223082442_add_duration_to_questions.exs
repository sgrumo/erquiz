defmodule ErQuiz.Repo.Migrations.AddDurationToQuestions do
  use Ecto.Migration

  def change do
    alter table(:questions) do
      add :duration, :integer, null: false, default: 10
    end
  end
end
