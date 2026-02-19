defmodule ErQuiz.Repo.Migrations.CreateUsers do
  use Ecto.Migration

  @disable_ddl_transaction true
  @disable_migration_lock true

  def change do
    create table(:users, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :firebase_uid, :string, null: false
      add :email, :string
      add :name, :string

      timestamps(type: :utc_datetime)
    end

    create unique_index(:users, [:firebase_uid], concurrently: true)
    create index(:users, [:email], concurrently: true)
  end
end
