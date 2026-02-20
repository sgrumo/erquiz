defmodule ErQuizWeb.Channels.RoomChannel do
  @moduledoc """
  Channel for real-time quiz room interaction.

  Players join via `room:{room_id}`. The first player to join becomes admin.
  Admin can ban players and update max_players.
  """

  use ErQuizWeb, :channel

  alias ErQuiz.Rooms.RoomServer

  @allowed_messages ~w(admin:ban_player admin:update_max_players)

  @impl true
  @spec join(String.t(), map(), Phoenix.Socket.t()) ::
          {:ok, map(), Phoenix.Socket.t()} | {:error, map()}
  def join("room:" <> room_id, _params, socket) do
    player_info = %{
      id: socket.assigns.player_id,
      name: socket.assigns.player_name
    }

    case RoomServer.join(room_id, player_info) do
      {:ok, state} ->
        Phoenix.PubSub.subscribe(ErQuiz.PubSub, "room:#{room_id}")
        socket = assign(socket, :room_id, room_id)
        {:ok, state_to_response(state), socket}

      {:error, reason} ->
        {:error, %{reason: to_string(reason)}}
    end
  end

  @impl true
  @spec handle_in(String.t(), map(), Phoenix.Socket.t()) ::
          {:reply, {:ok, map()} | {:error, map()}, Phoenix.Socket.t()}
          | {:noreply, Phoenix.Socket.t()}
  def handle_in(event, payload, socket) when event in @allowed_messages do
    handle_message(event, payload, socket)
  end

  def handle_in(_event, _payload, socket) do
    {:reply, {:error, %{reason: "unknown_message"}}, socket}
  end

  @impl true
  @spec handle_info(term(), Phoenix.Socket.t()) :: {:noreply, Phoenix.Socket.t()}
  def handle_info({:room_state_updated, state}, socket) do
    push(socket, "room:state_updated", state_to_response(state))
    {:noreply, socket}
  end

  def handle_info({:player_banned, player_id}, socket) do
    if socket.assigns.player_id == player_id do
      push(socket, "room:you_were_banned", %{})
    end

    {:noreply, socket}
  end

  @impl true
  @spec terminate(term(), Phoenix.Socket.t()) :: :ok
  def terminate(_reason, socket) do
    if room_id = socket.assigns[:room_id] do
      RoomServer.leave(room_id, socket.assigns.player_id)
    end

    :ok
  end

  # --- Private ---

  defp handle_message("admin:ban_player", %{"player_id" => player_id}, socket) do
    case RoomServer.ban_player(socket.assigns.room_id, socket.assigns.player_id, player_id) do
      {:ok, state} -> {:reply, {:ok, state_to_response(state)}, socket}
      {:error, reason} -> {:reply, {:error, %{reason: to_string(reason)}}, socket}
    end
  end

  defp handle_message("admin:update_max_players", %{"max_players" => max}, socket) do
    case RoomServer.update_max_players(socket.assigns.room_id, socket.assigns.player_id, max) do
      {:ok, state} -> {:reply, {:ok, state_to_response(state)}, socket}
      {:error, reason} -> {:reply, {:error, %{reason: to_string(reason)}}, socket}
    end
  end

  defp handle_message(_event, _payload, socket) do
    {:reply, {:error, %{reason: "invalid_payload"}}, socket}
  end

  defp state_to_response(state) do
    %{
      room_id: state.room_id,
      quiz_id: state.quiz_id,
      admin_id: state.admin_id,
      max_players: state.max_players,
      players:
        Enum.map(state.players, fn {id, player} ->
          %{id: id, name: player.name, joined_at: DateTime.to_iso8601(player.joined_at)}
        end)
    }
  end
end
