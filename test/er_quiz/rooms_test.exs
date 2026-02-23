defmodule ErQuiz.RoomsTest do
  use ErQuiz.DataCase, async: true

  alias ErQuiz.Rooms

  setup do
    user = insert(:user)
    quiz = insert(:quiz, user: user)
    %{quiz: quiz}
  end

  describe "open_room/2" do
    test "opens a room and returns room_id", %{quiz: quiz} do
      assert {:ok, room_id} = Rooms.open_room(quiz, 10)
      assert is_binary(room_id)
      assert Rooms.room_exists?(room_id)
    end

    test "rejects max_players below 2", %{quiz: quiz} do
      assert {:error, :invalid_max} = Rooms.open_room(quiz, 1)
    end

    test "rejects max_players above 50", %{quiz: quiz} do
      assert {:error, :invalid_max} = Rooms.open_room(quiz, 51)
    end

    test "allows boundary values", %{quiz: quiz} do
      assert {:ok, room_id} = Rooms.open_room(quiz, 2)
      :ok = Rooms.close_room(room_id)
      Process.sleep(50)
      assert {:ok, _} = Rooms.open_room(quiz, 50)
    end

    test "rejects when user already has an active room", %{quiz: quiz} do
      assert {:ok, _room_id} = Rooms.open_room(quiz, 10)
      assert {:error, :room_already_active} = Rooms.open_room(quiz, 10)
    end
  end

  describe "close_room/1" do
    test "closes an existing room", %{quiz: quiz} do
      {:ok, room_id} = Rooms.open_room(quiz, 10)

      assert :ok = Rooms.close_room(room_id)
      # Registry cleanup is async, give it a moment
      Process.sleep(10)
      refute Rooms.room_exists?(room_id)
    end

    test "returns error for non-existent room" do
      assert {:error, :room_not_found} = Rooms.close_room(Ecto.UUID.generate())
    end
  end

  describe "get_room_state/1" do
    test "returns room state", %{quiz: quiz} do
      {:ok, room_id} = Rooms.open_room(quiz, 10)

      assert {:ok, state} = Rooms.get_room_state(room_id)
      assert state.room_id == room_id
      assert state.max_players == 10
    end

    test "returns error for non-existent room" do
      assert {:error, :room_not_found} = Rooms.get_room_state(Ecto.UUID.generate())
    end
  end

  describe "room_exists?/1" do
    test "returns true for existing room", %{quiz: quiz} do
      {:ok, room_id} = Rooms.open_room(quiz, 10)
      assert Rooms.room_exists?(room_id)
    end

    test "returns false for non-existent room" do
      refute Rooms.room_exists?(Ecto.UUID.generate())
    end
  end
end
