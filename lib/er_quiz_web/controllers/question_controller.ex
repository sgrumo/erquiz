defmodule ErQuizWeb.QuestionController do
  use ErQuizWeb, :controller

  alias ErQuiz.Quizzes

  action_fallback ErQuizWeb.FallbackController

  @spec index(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def index(conn, %{"quiz_id" => quiz_id}) do
    with {:ok, _quiz} <- Quizzes.get_quiz_for_user!(quiz_id, current_user_id(conn)) do
      questions = Quizzes.list_questions(quiz_id)
      json(conn, %{data: Enum.map(questions, &question_json/1)})
    end
  end

  @spec show(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def show(conn, %{"quiz_id" => quiz_id, "id" => id}) do
    with {:ok, _quiz} <- Quizzes.get_quiz_for_user!(quiz_id, current_user_id(conn)) do
      case Quizzes.get_question(id, quiz_id) do
        nil -> {:error, :not_found}
        question -> json(conn, %{data: question_json(question)})
      end
    end
  end

  @spec create(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def create(conn, %{"quiz_id" => quiz_id, "question" => question_params}) do
    with {:ok, quiz} <- Quizzes.get_quiz_for_user!(quiz_id, current_user_id(conn)),
         {:ok, question} <- Quizzes.create_question(quiz, question_params) do
      conn
      |> put_status(:created)
      |> json(%{data: question_json(question)})
    end
  end

  @spec update(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def update(conn, %{"quiz_id" => quiz_id, "id" => id, "question" => question_params}) do
    with {:ok, _quiz} <- Quizzes.get_quiz_for_user!(quiz_id, current_user_id(conn)),
         {:ok, question} <- Quizzes.get_question!(id, quiz_id),
         {:ok, question} <- Quizzes.update_question(question, question_params) do
      json(conn, %{data: question_json(question)})
    end
  end

  @spec delete(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def delete(conn, %{"quiz_id" => quiz_id, "id" => id}) do
    with {:ok, _quiz} <- Quizzes.get_quiz_for_user!(quiz_id, current_user_id(conn)),
         {:ok, question} <- Quizzes.get_question!(id, quiz_id),
         {:ok, _question} <- Quizzes.delete_question(question) do
      send_resp(conn, :no_content, "")
    end
  end

  defp current_user_id(conn), do: conn.assigns.current_user.id

  defp question_json(question) do
    %{
      id: question.id,
      text: question.text,
      type: question.type,
      position: question.position,
      quiz_id: question.quiz_id,
      answers: Enum.map(question.answers, &answer_json/1),
      inserted_at: question.inserted_at,
      updated_at: question.updated_at
    }
  end

  defp answer_json(answer) do
    %{
      id: answer.id,
      text: answer.text,
      is_correct: answer.is_correct,
      position: answer.position
    }
  end
end
