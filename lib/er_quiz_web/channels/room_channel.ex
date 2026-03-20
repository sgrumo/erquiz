defmodule ErQuizWeb.Channels.RoomChannel do
  @moduledoc """
  Channel for real-time quiz room interaction.

  Players join via `room:{room_id}` as pending. Admin manages via LiveView.
  """

  use ErQuizWeb, :channel

  alias ErQuiz.Rooms.RoomServer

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
          {:reply, {:error, map()}, Phoenix.Socket.t()}
  def handle_in(_event, _payload, socket) do
    {:reply, {:error, %{reason: "unknown_message"}}, socket}
  end

  @impl true
  @spec handle_info(term(), Phoenix.Socket.t()) :: {:noreply, Phoenix.Socket.t()}
  def handle_info({:room_state_updated, state}, socket) do
    push(socket, "room:state_updated", state_to_response(state))
    {:noreply, socket}
  end

  def handle_info({:player_accepted, player_id}, socket) do
    if socket.assigns.player_id == player_id do
      push(socket, "room:you_were_accepted", %{})
    end

    {:noreply, socket}
  end

  def handle_info({:player_banned, player_id}, socket) do
    if socket.assigns.player_id == player_id do
      push(socket, "room:you_were_banned", %{})
    end

    {:noreply, socket}
  end

  def handle_info({:game_state_updated, _data}, socket), do: {:noreply, socket}
  def handle_info({:game_stopped, _}, socket), do: {:noreply, socket}
  def handle_info({:answer_count_updated, _count}, socket), do: {:noreply, socket}
  def handle_info({:answer_acknowledged, _id}, socket), do: {:noreply, socket}

  @impl true
  @spec terminate(term(), Phoenix.Socket.t()) :: :ok
  def terminate(_reason, socket) do
    if room_id = socket.assigns[:room_id] do
      RoomServer.leave(room_id, socket.assigns.player_id)
    end

    :ok
  end

  # --- Private ---

  defp state_to_response(state) do
    %{
      room_id: state.room_id,
      quiz_id: state.quiz_id,
      max_players: state.max_players,
      players:
        Enum.map(state.players, fn {id, player} ->
          %{id: id, name: player.name, joined_at: DateTime.to_iso8601(player.joined_at)}
        end)
    }
  end
end
