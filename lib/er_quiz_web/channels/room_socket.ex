defmodule ErQuizWeb.Channels.RoomSocket do
  use Phoenix.Socket

  channel "room:*", ErQuizWeb.Channels.RoomChannel

  @impl true
  @spec connect(map(), Phoenix.Socket.t(), map()) :: {:ok, Phoenix.Socket.t()} | :error
  def connect(params, socket, _connect_info) do
    player_name = Map.get(params, "name", "Anonymous")
    player_id = Ecto.UUID.generate()

    socket =
      socket
      |> assign(:player_id, player_id)
      |> assign(:player_name, player_name)

    {:ok, socket}
  end

  @impl true
  @spec id(Phoenix.Socket.t()) :: String.t()
  def id(socket), do: "player:#{socket.assigns.player_id}"
end
