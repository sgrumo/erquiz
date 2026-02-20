defmodule ErQuiz.Repo.Migrations.CreateQuestionsAndAnswers do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def change do
    create table(:questions, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :text, :text, null: false
      add :type, :string, null: false, default: "multiple_choice"
      add :position, :integer, null: false, default: 0
      add :quiz_id, references(:quizzes, type: :binary_id, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:questions, [:quiz_id], concurrently: true)

    create table(:answers, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :text, :text, null: false
      add :is_correct, :boolean, null: false, default: false
      add :position, :integer, null: false, default: 0

      add :question_id, references(:questions, type: :binary_id, on_delete: :delete_all),
        null: false

      timestamps(type: :utc_datetime)
    end

    create index(:answers, [:question_id], concurrently: true)
  end
end
