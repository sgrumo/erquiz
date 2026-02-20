defmodule ErQuiz.Rooms do
  @moduledoc "Room management for live quiz sessions."

  alias ErQuiz.Quizzes.Quiz
  alias ErQuiz.Rooms.{RoomServer, RoomSupervisor}

  @spec open_room(Quiz.t(), pos_integer()) :: {:ok, String.t()} | {:error, atom()}
  def open_room(%Quiz{} = quiz, max_players) when max_players >= 2 and max_players <= 50 do
    room_id = Ecto.UUID.generate()

    case RoomSupervisor.start_room(%{room_id: room_id, quiz: quiz, max_players: max_players}) do
      {:ok, _pid} -> {:ok, room_id}
      {:error, reason} -> {:error, reason}
    end
  end

  def open_room(%Quiz{}, _max_players), do: {:error, :invalid_max}

  @spec close_room(String.t()) :: :ok | {:error, :room_not_found}
  def close_room(room_id) do
    RoomSupervisor.stop_room(room_id)
  end

  @spec get_room_state(String.t()) :: {:ok, RoomServer.state()} | {:error, :room_not_found}
  def get_room_state(room_id) do
    RoomServer.get_state(room_id)
  end

  @spec room_exists?(String.t()) :: boolean()
  def room_exists?(room_id) do
    RoomServer.room_exists?(room_id)
  end
end
