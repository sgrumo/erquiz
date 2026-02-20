defmodule ErQuizWeb.QuizController do
  use ErQuizWeb, :controller

  alias ErQuiz.Quizzes

  action_fallback ErQuizWeb.FallbackController

  @spec index(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def index(conn, _params) do
    quizzes = Quizzes.list_quizzes_for_user(conn.assigns.current_user.id)
    json(conn, %{data: Enum.map(quizzes, &quiz_json/1)})
  end

  @spec show(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def show(conn, %{"id" => id}) do
    case Quizzes.get_quiz_for_user(id, conn.assigns.current_user.id) do
      nil -> {:error, :not_found}
      quiz -> json(conn, %{data: quiz_json(quiz)})
    end
  end

  @spec create(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def create(conn, %{"quiz" => quiz_params}) do
    with {:ok, quiz} <- Quizzes.create_quiz(conn.assigns.current_user, quiz_params) do
      conn
      |> put_status(:created)
      |> json(%{data: quiz_json(quiz)})
    end
  end

  @spec update(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def update(conn, %{"id" => id, "quiz" => quiz_params}) do
    with {:ok, quiz} <- Quizzes.get_quiz_for_user!(id, conn.assigns.current_user.id),
         {:ok, quiz} <- Quizzes.update_quiz(quiz, quiz_params) do
      json(conn, %{data: quiz_json(quiz)})
    end
  end

  @spec delete(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def delete(conn, %{"id" => id}) do
    with {:ok, quiz} <- Quizzes.get_quiz_for_user!(id, conn.assigns.current_user.id),
         {:ok, _quiz} <- Quizzes.delete_quiz(quiz) do
      send_resp(conn, :no_content, "")
    end
  end

  defp quiz_json(quiz) do
    base = %{
      id: quiz.id,
      title: quiz.title,
      description: quiz.description,
      user_id: quiz.user_id,
      inserted_at: quiz.inserted_at,
      updated_at: quiz.updated_at
    }

    case quiz.questions do
      %Ecto.Association.NotLoaded{} -> base
      questions -> Map.put(base, :questions, Enum.map(questions, &question_json/1))
    end
  end

  defp question_json(question) do
    %{
      id: question.id,
      text: question.text,
      type: question.type,
      position: question.position,
      answers: Enum.map(question.answers, &answer_json/1)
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
