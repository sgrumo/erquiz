defmodule ErQuiz.Rooms.RoomServer do
  @moduledoc """
  GenServer managing a single quiz room.

  Each room is an independent process holding its own state:
  players, admin, max_players, banned list.

  State changes are broadcast via PubSub to `room:{room_id}`.
  """

  use GenServer

  alias ErQuiz.Quizzes.Quiz

  @type player :: %{
          id: String.t(),
          name: String.t(),
          joined_at: DateTime.t()
        }

  @type state :: %{
          room_id: String.t(),
          quiz_id: String.t(),
          quiz: Quiz.t(),
          admin_id: String.t() | nil,
          players: %{String.t() => player()},
          max_players: pos_integer(),
          banned: MapSet.t(String.t())
        }

  @min_players 2
  @max_players 50

  # --- Client API ---

  @spec start_link(map()) :: GenServer.on_start()
  def start_link(opts) do
    room_id = opts.room_id
    GenServer.start_link(__MODULE__, opts, name: via(room_id))
  end

  @spec join(String.t(), map()) ::
          {:ok, state()} | {:error, :room_full} | {:error, :banned} | {:error, :room_not_found}
  def join(room_id, player_info) do
    call(room_id, {:join, player_info})
  end

  @spec leave(String.t(), String.t()) :: :ok | {:error, :room_not_found}
  def leave(room_id, player_id) do
    call(room_id, {:leave, player_id})
  end

  @spec ban_player(String.t(), String.t(), String.t()) ::
          {:ok, state()} | {:error, :not_admin} | {:error, :room_not_found}
  def ban_player(room_id, admin_id, player_id) do
    call(room_id, {:ban_player, admin_id, player_id})
  end

  @spec update_max_players(String.t(), String.t(), pos_integer()) ::
          {:ok, state()}
          | {:error, :not_admin}
          | {:error, :invalid_max}
          | {:error, :room_not_found}
  def update_max_players(room_id, admin_id, max) do
    call(room_id, {:update_max_players, admin_id, max})
  end

  @spec get_state(String.t()) :: {:ok, state()} | {:error, :room_not_found}
  def get_state(room_id) do
    call(room_id, :get_state)
  end

  @spec room_exists?(String.t()) :: boolean()
  def room_exists?(room_id) do
    case Registry.lookup(ErQuiz.Rooms.Registry, room_id) do
      [{_pid, _}] -> true
      [] -> false
    end
  end

  # --- Server Callbacks ---

  @impl true
  def init(opts) do
    state = %{
      room_id: opts.room_id,
      quiz_id: opts.quiz.id,
      quiz: opts.quiz,
      admin_id: nil,
      players: %{},
      max_players: opts.max_players,
      banned: MapSet.new()
    }

    {:ok, state}
  end

  @impl true
  def handle_call({:join, player_info}, _from, state) do
    player_id = player_info.id

    cond do
      MapSet.member?(state.banned, player_id) ->
        {:reply, {:error, :banned}, state}

      state.admin_id != nil and player_id != state.admin_id and
          map_size(state.players) - admin_count(state) >= state.max_players ->
        {:reply, {:error, :room_full}, state}

      true ->
        player = %{
          id: player_id,
          name: player_info[:name] || "Anonymous",
          joined_at: DateTime.utc_now()
        }

        new_state =
          if state.admin_id == nil do
            %{state | admin_id: player_id, players: Map.put(state.players, player_id, player)}
          else
            %{state | players: Map.put(state.players, player_id, player)}
          end

        :telemetry.execute([:er_quiz, :rooms, :join], %{count: 1}, %{room_id: state.room_id})
        broadcast(new_state)
        {:reply, {:ok, sanitize_state(new_state)}, new_state}
    end
  end

  def handle_call({:leave, player_id}, _from, state) do
    new_state = %{state | players: Map.delete(state.players, player_id)}
    :telemetry.execute([:er_quiz, :rooms, :leave], %{count: 1}, %{room_id: state.room_id})
    broadcast(new_state)
    {:reply, :ok, new_state}
  end

  def handle_call({:ban_player, admin_id, player_id}, _from, state) do
    cond do
      state.admin_id != admin_id ->
        {:reply, {:error, :not_admin}, state}

      admin_id == player_id ->
        {:reply, {:error, :cannot_ban_self}, state}

      true ->
        new_state = %{
          state
          | players: Map.delete(state.players, player_id),
            banned: MapSet.put(state.banned, player_id)
        }

        broadcast_ban(new_state, player_id)
        broadcast(new_state)
        {:reply, {:ok, sanitize_state(new_state)}, new_state}
    end
  end

  def handle_call({:update_max_players, admin_id, max}, _from, state) do
    cond do
      state.admin_id != admin_id ->
        {:reply, {:error, :not_admin}, state}

      max < @min_players or max > @max_players ->
        {:reply, {:error, :invalid_max}, state}

      true ->
        new_state = %{state | max_players: max}
        broadcast(new_state)
        {:reply, {:ok, sanitize_state(new_state)}, new_state}
    end
  end

  def handle_call(:get_state, _from, state) do
    {:reply, {:ok, sanitize_state(state)}, state}
  end

  # --- Private ---

  defp via(room_id) do
    {:via, Registry, {ErQuiz.Rooms.Registry, room_id}}
  end

  defp call(room_id, message) do
    case Registry.lookup(ErQuiz.Rooms.Registry, room_id) do
      [{pid, _}] -> GenServer.call(pid, message)
      [] -> {:error, :room_not_found}
    end
  end

  defp admin_count(%{admin_id: nil}), do: 0

  defp admin_count(%{admin_id: admin_id, players: players}) do
    if Map.has_key?(players, admin_id), do: 1, else: 0
  end

  defp sanitize_state(state) do
    Map.drop(state, [:quiz])
  end

  defp broadcast(state) do
    Phoenix.PubSub.broadcast(
      ErQuiz.PubSub,
      "room:#{state.room_id}",
      {:room_state_updated, sanitize_state(state)}
    )
  end

  defp broadcast_ban(state, player_id) do
    Phoenix.PubSub.broadcast(
      ErQuiz.PubSub,
      "room:#{state.room_id}",
      {:player_banned, player_id}
    )
  end
end
