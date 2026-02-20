defmodule ErQuiz.Quizzes.Answer do
  @moduledoc false

  use Ecto.Schema
  import Ecto.Changeset

  alias ErQuiz.Quizzes.Question

  @type t :: %__MODULE__{
          id: Ecto.UUID.t() | nil,
          text: String.t(),
          is_correct: boolean(),
          position: integer(),
          question_id: Ecto.UUID.t() | nil,
          question: Question.t() | Ecto.Association.NotLoaded.t(),
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "answers" do
    field :text, :string
    field :is_correct, :boolean, default: false
    field :position, :integer, default: 0

    belongs_to :question, Question

    timestamps(type: :utc_datetime)
  end

  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(answer, attrs) do
    answer
    |> cast(attrs, [:text, :is_correct, :position])
    |> validate_required([:text])
  end
end
