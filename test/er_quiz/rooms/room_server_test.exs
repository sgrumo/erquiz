defmodule ErQuiz.Rooms.RoomServerTest do
  use ErQuiz.DataCase, async: true

  alias ErQuiz.Rooms.RoomServer

  setup do
    user = insert(:user)
    quiz = insert(:quiz, user: user)

    opts = %{room_id: Ecto.UUID.generate(), quiz: quiz, max_players: 10}
    {:ok, pid} = start_supervised({RoomServer, opts})

    %{room_id: opts.room_id, quiz: quiz, pid: pid}
  end

  describe "join/2" do
    test "first player becomes admin", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}

      assert {:ok, state} = RoomServer.join(room_id, player)
      assert state.admin_id == player.id
      assert Map.has_key?(state.players, player.id)
    end

    test "second player joins as regular player", %{room_id: room_id} do
      admin = %{id: Ecto.UUID.generate(), name: "Admin"}
      player = %{id: Ecto.UUID.generate(), name: "Player"}

      {:ok, _} = RoomServer.join(room_id, admin)
      {:ok, state} = RoomServer.join(room_id, player)

      assert state.admin_id == admin.id
      assert Map.has_key?(state.players, player.id)
    end

    test "returns error when room is full", %{room_id: room_id} do
      # Room has max_players: 10
      admin = %{id: Ecto.UUID.generate(), name: "Admin"}
      {:ok, _} = RoomServer.join(room_id, admin)

      # Fill the room with 10 players (not counting admin)
      for i <- 1..10 do
        player = %{id: Ecto.UUID.generate(), name: "Player #{i}"}
        {:ok, _} = RoomServer.join(room_id, player)
      end

      extra = %{id: Ecto.UUID.generate(), name: "Extra"}
      assert {:error, :room_full} = RoomServer.join(room_id, extra)
    end

    test "banned player cannot rejoin", %{room_id: room_id} do
      admin = %{id: Ecto.UUID.generate(), name: "Admin"}
      player = %{id: Ecto.UUID.generate(), name: "BadPlayer"}

      {:ok, _} = RoomServer.join(room_id, admin)
      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.ban_player(room_id, admin.id, player.id)

      assert {:error, :banned} = RoomServer.join(room_id, player)
    end

    test "player name defaults to Anonymous", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate()}

      {:ok, state} = RoomServer.join(room_id, player)
      assert state.players[player.id].name == "Anonymous"
    end
  end

  describe "leave/2" do
    test "removes player from room", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)

      assert :ok = RoomServer.leave(room_id, player.id)
      {:ok, state} = RoomServer.get_state(room_id)
      refute Map.has_key?(state.players, player.id)
    end
  end

  describe "ban_player/3" do
    test "admin can ban a player", %{room_id: room_id} do
      admin = %{id: Ecto.UUID.generate(), name: "Admin"}
      player = %{id: Ecto.UUID.generate(), name: "BadPlayer"}

      {:ok, _} = RoomServer.join(room_id, admin)
      {:ok, _} = RoomServer.join(room_id, player)

      assert {:ok, state} = RoomServer.ban_player(room_id, admin.id, player.id)
      refute Map.has_key?(state.players, player.id)
      assert MapSet.member?(state.banned, player.id)
    end

    test "non-admin cannot ban", %{room_id: room_id} do
      admin = %{id: Ecto.UUID.generate(), name: "Admin"}
      player1 = %{id: Ecto.UUID.generate(), name: "Player1"}
      player2 = %{id: Ecto.UUID.generate(), name: "Player2"}

      {:ok, _} = RoomServer.join(room_id, admin)
      {:ok, _} = RoomServer.join(room_id, player1)
      {:ok, _} = RoomServer.join(room_id, player2)

      assert {:error, :not_admin} = RoomServer.ban_player(room_id, player1.id, player2.id)
    end

    test "admin cannot ban themselves", %{room_id: room_id} do
      admin = %{id: Ecto.UUID.generate(), name: "Admin"}
      {:ok, _} = RoomServer.join(room_id, admin)

      assert {:error, :cannot_ban_self} = RoomServer.ban_player(room_id, admin.id, admin.id)
    end
  end

  describe "update_max_players/3" do
    test "admin can update max players", %{room_id: room_id} do
      admin = %{id: Ecto.UUID.generate(), name: "Admin"}
      {:ok, _} = RoomServer.join(room_id, admin)

      assert {:ok, state} = RoomServer.update_max_players(room_id, admin.id, 20)
      assert state.max_players == 20
    end

    test "non-admin cannot update max players", %{room_id: room_id} do
      admin = %{id: Ecto.UUID.generate(), name: "Admin"}
      player = %{id: Ecto.UUID.generate(), name: "Player"}

      {:ok, _} = RoomServer.join(room_id, admin)
      {:ok, _} = RoomServer.join(room_id, player)

      assert {:error, :not_admin} = RoomServer.update_max_players(room_id, player.id, 20)
    end

    test "rejects invalid max players values", %{room_id: room_id} do
      admin = %{id: Ecto.UUID.generate(), name: "Admin"}
      {:ok, _} = RoomServer.join(room_id, admin)

      assert {:error, :invalid_max} = RoomServer.update_max_players(room_id, admin.id, 1)
      assert {:error, :invalid_max} = RoomServer.update_max_players(room_id, admin.id, 51)
    end
  end

  describe "get_state/1" do
    test "returns current room state", %{room_id: room_id} do
      assert {:ok, state} = RoomServer.get_state(room_id)
      assert state.room_id == room_id
      assert state.players == %{}
      assert state.admin_id == nil
    end

    test "state does not include quiz struct", %{room_id: room_id} do
      {:ok, state} = RoomServer.get_state(room_id)
      refute Map.has_key?(state, :quiz)
    end
  end

  describe "room_exists?/1" do
    test "returns true for existing room", %{room_id: room_id} do
      assert RoomServer.room_exists?(room_id)
    end

    test "returns false for non-existent room" do
      refute RoomServer.room_exists?(Ecto.UUID.generate())
    end
  end

  describe "room not found" do
    test "join returns error for non-existent room" do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      assert {:error, :room_not_found} = RoomServer.join(Ecto.UUID.generate(), player)
    end

    test "get_state returns error for non-existent room" do
      assert {:error, :room_not_found} = RoomServer.get_state(Ecto.UUID.generate())
    end
  end
end
