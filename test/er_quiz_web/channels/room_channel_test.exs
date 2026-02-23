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
    test "player can join an existing room as pending", %{socket: socket, room_id: room_id} do
      assert {:ok, response, _socket} = subscribe_and_join(socket, RoomChannel, "room:#{room_id}")
      assert response.room_id == room_id
      # Players join as pending, so accepted players list is empty
      assert response.players == []
    end

    test "returns error for non-existent room", %{socket: socket} do
      assert {:error, %{reason: "room_not_found"}} =
               subscribe_and_join(socket, RoomChannel, "room:#{Ecto.UUID.generate()}")
    end

    test "multiple players can join", %{room_id: room_id} do
      {:ok, socket1} = connect(RoomSocket, %{"name" => "Player1"})
      socket1 = Phoenix.Socket.assign(socket1, :player_id, Ecto.UUID.generate())
      socket1 = Phoenix.Socket.assign(socket1, :player_name, "Player1")
      {:ok, _, _} = subscribe_and_join(socket1, RoomChannel, "room:#{room_id}")

      {:ok, socket2} = connect(RoomSocket, %{"name" => "Player2"})
      socket2 = Phoenix.Socket.assign(socket2, :player_id, Ecto.UUID.generate())
      socket2 = Phoenix.Socket.assign(socket2, :player_name, "Player2")
      {:ok, _response, _} = subscribe_and_join(socket2, RoomChannel, "room:#{room_id}")
    end
  end

  describe "unknown messages" do
    test "unknown message returns error", %{socket: socket, room_id: room_id} do
      {:ok, _, socket} = subscribe_and_join(socket, RoomChannel, "room:#{room_id}")

      ref = push(socket, "some:unknown_message", %{})
      assert_reply ref, :error, %{reason: "unknown_message"}
    end

    test "admin:ban_player returns unknown_message", %{socket: socket, room_id: room_id} do
      {:ok, _, socket} = subscribe_and_join(socket, RoomChannel, "room:#{room_id}")

      ref = push(socket, "admin:ban_player", %{"player_id" => Ecto.UUID.generate()})
      assert_reply ref, :error, %{reason: "unknown_message"}
    end
  end
end
