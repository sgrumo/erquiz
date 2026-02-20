defmodule ErQuizWeb.RoomLive do
  @moduledoc "LiveView for admin room monitoring."

  use ErQuizWeb, :live_view

  alias ErQuiz.Rooms

  @impl true
  @spec mount(map(), map(), Phoenix.LiveView.Socket.t()) ::
          {:ok, Phoenix.LiveView.Socket.t()} | {:ok, Phoenix.LiveView.Socket.t(), keyword()}
  def mount(%{"room_id" => room_id}, _session, socket) do
    case Rooms.get_room_state(room_id) do
      {:ok, state} ->
        if connected?(socket) do
          Phoenix.PubSub.subscribe(ErQuiz.PubSub, "room:#{room_id}")
        end

        {:ok,
         assign(socket,
           room_id: room_id,
           room_state: state,
           page_title: "Room #{String.slice(room_id, 0..7)}"
         )}

      {:error, :room_not_found} ->
        {:ok,
         socket
         |> put_flash(:error, "Room not found")
         |> assign(room_id: room_id, room_state: nil, page_title: "Room Not Found")}
    end
  end

  @impl true
  @spec handle_info(term(), Phoenix.LiveView.Socket.t()) ::
          {:noreply, Phoenix.LiveView.Socket.t()}
  def handle_info({:room_state_updated, state}, socket) do
    {:noreply, assign(socket, :room_state, state)}
  end

  def handle_info({:player_banned, _player_id}, socket) do
    {:noreply, socket}
  end

  @impl true
  @spec render(map()) :: Phoenix.LiveView.Rendered.t()
  def render(assigns) do
    ~H"""
    <div style="font-family: sans-serif; max-width: 800px; margin: 0 auto; padding: 20px;">
      <h1>Room Monitor</h1>

      <%= if @room_state do %>
        <div style="margin-bottom: 20px;">
          <h2>Room: {@room_id}</h2>
          <p><strong>Quiz ID:</strong> {@room_state.quiz_id}</p>
          <p><strong>Admin:</strong> {@room_state.admin_id || "None"}</p>
          <p><strong>Max Players:</strong> {@room_state.max_players}</p>
          <p><strong>Players:</strong> {map_size(@room_state.players)} / {@room_state.max_players}</p>
        </div>

        <h3>Players</h3>
        <%= if map_size(@room_state.players) == 0 do %>
          <p>No players yet.</p>
        <% else %>
          <table style="width: 100%; border-collapse: collapse;">
            <thead>
              <tr style="border-bottom: 2px solid #333;">
                <th style="text-align: left; padding: 8px;">Name</th>
                <th style="text-align: left; padding: 8px;">ID</th>
                <th style="text-align: left; padding: 8px;">Role</th>
              </tr>
            </thead>
            <tbody>
              <%= for {id, player} <- @room_state.players do %>
                <tr style="border-bottom: 1px solid #ddd;">
                  <td style="padding: 8px;">{player.name}</td>
                  <td style="padding: 8px; font-family: monospace; font-size: 0.85em;">
                    {String.slice(id, 0..7)}...
                  </td>
                  <td style="padding: 8px;">
                    <%= if id == @room_state.admin_id do %>
                      <strong>Admin</strong>
                    <% else %>
                      Player
                    <% end %>
                  </td>
                </tr>
              <% end %>
            </tbody>
          </table>
        <% end %>

        <h3>Banned Players</h3>
        <p>{MapSet.size(@room_state.banned)} player(s) banned</p>
      <% else %>
        <p>Room not found or has been closed.</p>
      <% end %>
    </div>
    """
  end
end
