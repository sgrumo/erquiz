defmodule ErQuizWeb.RoomController do
  use ErQuizWeb, :controller

  alias ErQuiz.{Quizzes, Rooms}

  action_fallback ErQuizWeb.FallbackController

  @spec create(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def create(conn, %{"quiz_id" => quiz_id} = params) do
    user_id = conn.assigns.current_user.id
    max_players = Map.get(params, "max_players", 10)

    with {:ok, quiz} <- Quizzes.get_quiz_for_user!(quiz_id, user_id),
         {:ok, room_id} <- Rooms.open_room(quiz, max_players) do
      conn
      |> put_status(:created)
      |> json(%{data: %{room_id: room_id}})
    end
  end
end
