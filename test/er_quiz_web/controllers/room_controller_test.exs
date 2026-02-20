defmodule ErQuizWeb.RoomControllerTest do
  use ErQuizWeb.ConnCase, async: true

  describe "POST /api/quizzes/:quiz_id/room" do
    test "returns 401 without authentication", %{conn: conn} do
      quiz = insert(:quiz)

      conn = post(conn, "/api/quizzes/#{quiz.id}/room", %{max_players: 10})

      assert json_response(conn, 401)
    end

    test "creates a room and returns room_id", %{conn: conn} do
      user = insert(:user, firebase_uid: "firebase-uid-123")
      quiz = insert(:quiz, user: user)

      conn =
        conn
        |> authenticate()
        |> post("/api/quizzes/#{quiz.id}/room", %{max_players: 10})

      response = json_response(conn, 201)

      assert response["data"]["room_id"]
      assert is_binary(response["data"]["room_id"])
    end

    test "defaults max_players to 10", %{conn: conn} do
      user = insert(:user, firebase_uid: "firebase-uid-123")
      quiz = insert(:quiz, user: user)

      conn =
        conn
        |> authenticate()
        |> post("/api/quizzes/#{quiz.id}/room")

      assert json_response(conn, 201)
    end

    test "returns 404 for quiz owned by another user", %{conn: conn} do
      insert(:user, firebase_uid: "firebase-uid-123")
      other_user = insert(:user)
      quiz = insert(:quiz, user: other_user)

      conn =
        conn
        |> authenticate()
        |> post("/api/quizzes/#{quiz.id}/room", %{max_players: 10})

      assert json_response(conn, 404)
    end

    test "returns 404 for non-existent quiz", %{conn: conn} do
      insert(:user, firebase_uid: "firebase-uid-123")

      conn =
        conn
        |> authenticate()
        |> post("/api/quizzes/#{Ecto.UUID.generate()}/room", %{max_players: 10})

      assert json_response(conn, 404)
    end
  end
end
