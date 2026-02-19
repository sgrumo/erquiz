defmodule ErQuiz.Quizzes do
  @moduledoc "Quiz management."

  import Ecto.Query

  alias ErQuiz.Accounts.User
  alias ErQuiz.Quizzes.Quiz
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
    |> Repo.one()
  end

  @spec get_quiz_for_user!(Ecto.UUID.t(), Ecto.UUID.t()) :: {:ok, Quiz.t()} | ErQuiz.Errors.t()
  def get_quiz_for_user!(id, user_id) do
    case get_quiz_for_user(id, user_id) do
      nil -> {:error, :not_found}
      quiz -> {:ok, quiz}
    end
  end

  @spec create_quiz(User.t(), map()) :: {:ok, Quiz.t()} | ErQuiz.Errors.t() | ErQuiz.Errors.t(map())
  def create_quiz(%User{id: user_id}, attrs) do
    %Quiz{user_id: user_id}
    |> Quiz.changeset(attrs)
    |> Repo.insert()
    |> handle_changeset_error()
  end

  @spec update_quiz(Quiz.t(), map()) :: {:ok, Quiz.t()} | ErQuiz.Errors.t() | ErQuiz.Errors.t(map())
  def update_quiz(%Quiz{} = quiz, attrs) do
    quiz
    |> Quiz.changeset(attrs)
    |> Repo.update()
    |> handle_changeset_error()
  end

  @spec delete_quiz(Quiz.t()) :: {:ok, Quiz.t()} | ErQuiz.Errors.t()
  def delete_quiz(%Quiz{} = quiz) do
    Repo.delete(quiz)
  end

  defp handle_changeset_error({:ok, quiz}), do: {:ok, quiz}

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
