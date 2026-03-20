defmodule ErQuiz.Quizzes.Question do
  @moduledoc false

  use Ecto.Schema
  import Ecto.Changeset

  alias ErQuiz.Quizzes.{Answer, Quiz}

  @type question_type :: String.t()
  @type t :: %__MODULE__{
          id: Ecto.UUID.t() | nil,
          text: String.t(),
          type: question_type(),
          position: integer(),
          duration: pos_integer(),
          quiz_id: Ecto.UUID.t() | nil,
          quiz: Quiz.t() | Ecto.Association.NotLoaded.t(),
          answers: [Answer.t()] | Ecto.Association.NotLoaded.t(),
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "questions" do
    field :text, :string
    field :type, :string, default: "multiple_choice"
    field :position, :integer, default: 0
    field :duration, :integer, default: 10

    belongs_to :quiz, Quiz

    has_many :answers, Answer, on_replace: :delete

    timestamps(type: :utc_datetime)
  end

  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(question, attrs) do
    question
    |> cast(attrs, [:text, :type, :position, :duration])
    |> validate_required([:text])
    |> validate_number(:duration, greater_than: 0, less_than_or_equal_to: 300)
    |> cast_assoc(:answers, with: &Answer.changeset/2)
    |> validate_answer_count()
    |> validate_correct_answer()
  end

  defp validate_answer_count(changeset) do
    case get_field(changeset, :type) do
      "multiple_choice" ->
        answers = get_field(changeset, :answers) || []
        count = length(answers)

        if count < 2 or count > 6 do
          add_error(changeset, :answers, "must have between 2 and 6 answers for multiple choice",
            count: count
          )
        else
          changeset
        end

      _ ->
        changeset
    end
  end

  defp validate_correct_answer(changeset) do
    answers = get_field(changeset, :answers) || []

    if answers != [] and not Enum.any?(answers, & &1.is_correct) do
      add_error(changeset, :answers, "at least one answer must be marked as correct")
    else
      changeset
    end
  end
end
