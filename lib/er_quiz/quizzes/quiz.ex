defmodule ErQuiz.Quizzes.Quiz do
  @moduledoc false

  use Ecto.Schema
  import Ecto.Changeset

  alias ErQuiz.Accounts.User
  alias ErQuiz.Quizzes.Question

  @type t :: %__MODULE__{
          id: Ecto.UUID.t() | nil,
          title: String.t(),
          description: String.t() | nil,
          user_id: Ecto.UUID.t() | nil,
          user: User.t() | Ecto.Association.NotLoaded.t(),
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "quizzes" do
    field :title, :string
    field :description, :string

    belongs_to :user, User

    has_many :questions, Question, on_replace: :delete

    timestamps(type: :utc_datetime)
  end

  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(quiz, attrs) do
    quiz
    |> cast(attrs, [:title, :description])
    |> validate_required([:title])
    |> cast_assoc(:questions, with: &Question.changeset/2)
  end
end
