defmodule ErQuiz.Rooms do
  @moduledoc "Room management for live quiz sessions."

  alias ErQuiz.Quizzes.Quiz
  alias ErQuiz.Rooms.{RoomServer, RoomSupervisor}

  @spec open_room(Quiz.t(), pos_integer()) :: {:ok, String.t()} | {:error, atom()}
  def open_room(%Quiz{} = quiz, max_players) when max_players >= 2 and max_players <= 50 do
    case RoomServer.find_room_for_user(quiz.user_id) do
      {:ok, _existing_room_id} ->
        {:error, :room_already_active}

      :none ->
        room_id = Ecto.UUID.generate()

        case RoomSupervisor.start_room(%{room_id: room_id, quiz: quiz, max_players: max_players}) do
          {:ok, _pid} -> {:ok, room_id}
          {:error, reason} -> {:error, reason}
        end
    end
  end

  def open_room(%Quiz{}, _max_players), do: {:error, :invalid_max}

  @spec find_active_room(String.t()) :: {:ok, String.t()} | :none
  def find_active_room(user_id) do
    RoomServer.find_room_for_user(user_id)
  end

  @spec close_room(String.t()) :: :ok | {:error, :room_not_found}
  def close_room(room_id) do
    RoomSupervisor.stop_room(room_id)
  end

  @spec accept_player(String.t(), String.t()) ::
          {:ok, RoomServer.state()}
          | {:error, :player_not_found | :room_full | :game_in_progress | :room_not_found}
  def accept_player(room_id, player_id) do
    RoomServer.accept_player(room_id, player_id)
  end

  @spec remove_player(String.t(), String.t()) ::
          {:ok, RoomServer.state()}
          | {:error, :player_not_found | :game_in_progress | :room_not_found}
  def remove_player(room_id, player_id) do
    RoomServer.remove_player(room_id, player_id)
  end

  @spec get_room_state(String.t()) :: {:ok, RoomServer.state()} | {:error, :room_not_found}
  def get_room_state(room_id) do
    RoomServer.get_state(room_id)
  end

  @spec join_player(String.t(), map()) ::
          {:ok, RoomServer.state()}
          | {:error, :room_full | :banned | :game_in_progress | :room_not_found}
  def join_player(room_id, player_info) do
    RoomServer.join(room_id, player_info)
  end

  @spec leave_player(String.t(), String.t()) :: :ok | {:error, :room_not_found}
  def leave_player(room_id, player_id) do
    RoomServer.leave(room_id, player_id)
  end

  @spec room_exists?(String.t()) :: boolean()
  def room_exists?(room_id) do
    RoomServer.room_exists?(room_id)
  end

  # --- Game flow ---

  @spec start_game(String.t()) ::
          {:ok, map()}
          | {:error, :no_players | :no_questions | :game_in_progress | :room_not_found}
  def start_game(room_id) do
    RoomServer.start_game(room_id)
  end

  @spec submit_answer(String.t(), String.t(), String.t()) ::
          {:ok, map()}
          | {:error,
             :not_in_question_phase
             | :not_a_player
             | :already_answered
             | :invalid_answer
             | :room_not_found}
  def submit_answer(room_id, player_id, answer_id) do
    RoomServer.submit_answer(room_id, player_id, answer_id)
  end

  @spec reveal_answer(String.t()) ::
          {:ok, map()} | {:error, :not_in_question_phase | :room_not_found}
  def reveal_answer(room_id) do
    RoomServer.reveal_answer(room_id)
  end

  @spec show_stats(String.t()) ::
          {:ok, map()} | {:error, :not_in_reveal_phase | :room_not_found}
  def show_stats(room_id) do
    RoomServer.show_stats(room_id)
  end

  @spec next_question(String.t()) ::
          {:ok, map()} | {:error, :not_in_stats_phase | :room_not_found}
  def next_question(room_id) do
    RoomServer.next_question(room_id)
  end

  @spec stop_game(String.t()) ::
          {:ok, RoomServer.state()} | {:error, :not_in_game | :room_not_found}
  def stop_game(room_id) do
    RoomServer.stop_game(room_id)
  end
end
