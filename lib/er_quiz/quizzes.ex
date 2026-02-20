defmodule ErQuiz.Quizzes do
  @moduledoc "Quiz management."

  import Ecto.Query

  alias ErQuiz.Accounts.User
  alias ErQuiz.Quizzes.{Question, Quiz}
  alias ErQuiz.Repo

  @spec list_quizzes_for_user(Ecto.UUID.t()) :: [Quiz.t()]
  def list_quizzes_for_user(user_id) do
    Quiz
    |> where(user_id: ^user_id)
    |> order_by(desc: :inserted_at)
    |> Repo.all()
  end

  @spec get_quiz_for_user(Ecto.UUID.t(), Ecto.UUID.t()) :: Quiz.t() | nil
  def get_quiz_for_user(id, user_id) do
    Quiz
    |> where(id: ^id, user_id: ^user_id)
    |> preload(questions: :answers)
    |> Repo.one()
  end

  @spec get_quiz_for_user!(Ecto.UUID.t(), Ecto.UUID.t()) :: {:ok, Quiz.t()} | ErQuiz.Errors.t()
  def get_quiz_for_user!(id, user_id) do
    case get_quiz_for_user(id, user_id) do
      nil -> {:error, :not_found}
      quiz -> {:ok, quiz}
    end
  end

  @spec create_quiz(User.t(), map()) ::
          {:ok, Quiz.t()} | ErQuiz.Errors.t() | ErQuiz.Errors.t(map())
  def create_quiz(%User{id: user_id}, attrs) do
    %Quiz{user_id: user_id}
    |> Quiz.changeset(attrs)
    |> Repo.insert()
    |> handle_changeset_error()
  end

  @spec update_quiz(Quiz.t(), map()) ::
          {:ok, Quiz.t()} | ErQuiz.Errors.t() | ErQuiz.Errors.t(map())
  def update_quiz(%Quiz{} = quiz, attrs) do
    quiz
    |> Repo.preload(questions: :answers)
    |> Quiz.changeset(attrs)
    |> Repo.update()
    |> handle_changeset_error()
    |> preload_questions()
  end

  @spec delete_quiz(Quiz.t()) :: {:ok, Quiz.t()} | ErQuiz.Errors.t()
  def delete_quiz(%Quiz{} = quiz) do
    Repo.delete(quiz)
  end

  # --- Questions ---

  @spec list_questions(Ecto.UUID.t()) :: [Question.t()]
  def list_questions(quiz_id) do
    Question
    |> where(quiz_id: ^quiz_id)
    |> order_by(asc: :position)
    |> preload(:answers)
    |> Repo.all()
  end

  @spec get_question(Ecto.UUID.t(), Ecto.UUID.t()) :: Question.t() | nil
  def get_question(id, quiz_id) do
    Question
    |> where(id: ^id, quiz_id: ^quiz_id)
    |> preload(:answers)
    |> Repo.one()
  end

  @spec get_question!(Ecto.UUID.t(), Ecto.UUID.t()) :: {:ok, Question.t()} | ErQuiz.Errors.t()
  def get_question!(id, quiz_id) do
    case get_question(id, quiz_id) do
      nil -> {:error, :not_found}
      question -> {:ok, question}
    end
  end

  @spec create_question(Quiz.t(), map()) ::
          {:ok, Question.t()} | ErQuiz.Errors.t() | ErQuiz.Errors.t(map())
  def create_question(%Quiz{id: quiz_id}, attrs) do
    %Question{quiz_id: quiz_id}
    |> Question.changeset(attrs)
    |> Repo.insert()
    |> handle_changeset_error()
    |> preload_answers()
  end

  @spec update_question(Question.t(), map()) ::
          {:ok, Question.t()} | ErQuiz.Errors.t() | ErQuiz.Errors.t(map())
  def update_question(%Question{} = question, attrs) do
    question
    |> Question.changeset(attrs)
    |> Repo.update()
    |> handle_changeset_error()
    |> preload_answers()
  end

  @spec delete_question(Question.t()) :: {:ok, Question.t()} | ErQuiz.Errors.t()
  def delete_question(%Question{} = question) do
    Repo.delete(question)
  end

  defp preload_answers({:ok, question}), do: {:ok, Repo.preload(question, :answers)}
  defp preload_answers(error), do: error

  defp preload_questions({:ok, quiz}),
    do: {:ok, Repo.preload(quiz, [questions: :answers], force: true)}

  defp preload_questions(error), do: error

  # --- Shared helpers ---

  defp handle_changeset_error({:ok, record}), do: {:ok, record}

  defp handle_changeset_error({:error, %Ecto.Changeset{} = changeset}) do
    errors =
      Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
        Regex.replace(~r"%{(\w+)}", message, fn _, key ->
          opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
        end)
      end)

    {:error, :unprocessable_entity, errors}
  end
end
