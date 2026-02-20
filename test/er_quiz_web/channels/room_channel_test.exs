defmodule ErQuizWeb.Channels.RoomChannelTest do
  use ErQuizWeb.ChannelCase, async: true

  alias ErQuizWeb.Channels.{RoomChannel, RoomSocket}

  setup do
    user = insert(:user)
    quiz = insert(:quiz, user: user)

    {:ok, room_id} = ErQuiz.Rooms.open_room(quiz, 10)

    player_id = Ecto.UUID.generate()

    {:ok, socket} =
      connect(RoomSocket, %{"name" => "TestPlayer"})

    socket = Phoenix.Socket.assign(socket, :player_id, player_id)
    socket = Phoenix.Socket.assign(socket, :player_name, "TestPlayer")

    %{socket: socket, room_id: room_id, player_id: player_id, quiz: quiz}
  end

  describe "join" do
    test "player can join an existing room", %{socket: socket, room_id: room_id} do
      assert {:ok, response, _socket} = subscribe_and_join(socket, RoomChannel, "room:#{room_id}")
      assert response.room_id == room_id
      assert response.admin_id == socket.assigns.player_id
    end

    test "returns error for non-existent room", %{socket: socket} do
      assert {:error, %{reason: "room_not_found"}} =
               subscribe_and_join(socket, RoomChannel, "room:#{Ecto.UUID.generate()}")
    end

    test "second player joins as non-admin", %{room_id: room_id} do
      # First player joins (admin)
      {:ok, socket1} = connect(RoomSocket, %{"name" => "Admin"})
      admin_id = Ecto.UUID.generate()
      socket1 = Phoenix.Socket.assign(socket1, :player_id, admin_id)
      socket1 = Phoenix.Socket.assign(socket1, :player_name, "Admin")
      {:ok, _, _} = subscribe_and_join(socket1, RoomChannel, "room:#{room_id}")

      # Second player joins
      {:ok, socket2} = connect(RoomSocket, %{"name" => "Player2"})
      player2_id = Ecto.UUID.generate()
      socket2 = Phoenix.Socket.assign(socket2, :player_id, player2_id)
      socket2 = Phoenix.Socket.assign(socket2, :player_name, "Player2")
      {:ok, response, _} = subscribe_and_join(socket2, RoomChannel, "room:#{room_id}")

      assert response.admin_id == admin_id
      assert length(response.players) == 2
    end
  end

  describe "admin:ban_player" do
    test "admin can ban a player", %{socket: socket, room_id: room_id, player_id: admin_id} do
      {:ok, _, socket} = subscribe_and_join(socket, RoomChannel, "room:#{room_id}")

      # Add a second player
      {:ok, socket2} = connect(RoomSocket, %{"name" => "BadPlayer"})
      player2_id = Ecto.UUID.generate()
      socket2 = Phoenix.Socket.assign(socket2, :player_id, player2_id)
      socket2 = Phoenix.Socket.assign(socket2, :player_name, "BadPlayer")
      {:ok, _, _} = subscribe_and_join(socket2, RoomChannel, "room:#{room_id}")

      ref = push(socket, "admin:ban_player", %{"player_id" => player2_id})
      assert_reply ref, :ok, response
      assert response.admin_id == admin_id

      player_ids = Enum.map(response.players, & &1.id)
      refute player2_id in player_ids
    end

    test "non-admin cannot ban", %{room_id: room_id} do
      # First player (admin)
      {:ok, socket1} = connect(RoomSocket, %{"name" => "Admin"})
      socket1 = Phoenix.Socket.assign(socket1, :player_id, Ecto.UUID.generate())
      socket1 = Phoenix.Socket.assign(socket1, :player_name, "Admin")
      {:ok, _, _} = subscribe_and_join(socket1, RoomChannel, "room:#{room_id}")

      # Second player tries to ban
      {:ok, socket2} = connect(RoomSocket, %{"name" => "Player"})
      player2_id = Ecto.UUID.generate()
      socket2 = Phoenix.Socket.assign(socket2, :player_id, player2_id)
      socket2 = Phoenix.Socket.assign(socket2, :player_name, "Player")
      {:ok, _, socket2} = subscribe_and_join(socket2, RoomChannel, "room:#{room_id}")

      ref = push(socket2, "admin:ban_player", %{"player_id" => Ecto.UUID.generate()})
      assert_reply ref, :error, %{reason: "not_admin"}
    end
  end

  describe "admin:update_max_players" do
    test "admin can update max players", %{socket: socket, room_id: room_id} do
      {:ok, _, socket} = subscribe_and_join(socket, RoomChannel, "room:#{room_id}")

      ref = push(socket, "admin:update_max_players", %{"max_players" => 25})
      assert_reply ref, :ok, response
      assert response.max_players == 25
    end

    test "rejects invalid max value", %{socket: socket, room_id: room_id} do
      {:ok, _, socket} = subscribe_and_join(socket, RoomChannel, "room:#{room_id}")

      ref = push(socket, "admin:update_max_players", %{"max_players" => 100})
      assert_reply ref, :error, %{reason: "invalid_max"}
    end
  end

  describe "unknown messages" do
    test "unknown message returns error", %{socket: socket, room_id: room_id} do
      {:ok, _, socket} = subscribe_and_join(socket, RoomChannel, "room:#{room_id}")

      ref = push(socket, "some:unknown_message", %{})
      assert_reply ref, :error, %{reason: "unknown_message"}
    end
  end
end
