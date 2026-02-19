defmodule ErQuizWeb.Plugs.RequireAuthTest do
  use ErQuizWeb.ConnCase, async: true

  alias ErQuiz.Accounts

  describe "RequireAuth plug" do
    test "returns 401 when no authorization header is present", %{conn: conn} do
      conn = get(conn, "/api/admin/users")

      assert json_response(conn, 401) == %{"errors" => %{"detail" => "Unauthorized"}}
    end

    test "returns 401 when authorization header has invalid format", %{conn: conn} do
      conn =
        conn
        |> put_req_header("authorization", "InvalidFormat token123")
        |> get("/api/admin/users")

      assert json_response(conn, 401) == %{"errors" => %{"detail" => "Unauthorized"}}
    end

    test "returns 401 when token is invalid", %{conn: conn} do
      conn =
        conn
        |> put_req_header("authorization", "Bearer invalid_token")
        |> get("/api/admin/users")

      assert json_response(conn, 401) == %{"errors" => %{"detail" => "Unauthorized"}}
    end

    test "creates a new user on first authentication", %{conn: conn} do
      assert Accounts.get_user_by_firebase_uid("firebase-uid-123") == nil

      conn |> authenticate() |> get("/api/admin/users")

      # User was created (even though the request is 403 since not superadmin)
      user = Accounts.get_user_by_firebase_uid("firebase-uid-123")
      assert user != nil
      assert user.email == "test@example.com"
      assert user.name == "Test User"
      assert user.role == :user
    end

    test "updates existing user on subsequent authentication", %{conn: conn} do
      insert(:user, firebase_uid: "firebase-uid-123", email: "old@example.com", name: "Old Name")

      conn |> authenticate() |> get("/api/admin/users")

      user = Accounts.get_user_by_firebase_uid("firebase-uid-123")
      assert user.email == "test@example.com"
      assert user.name == "Test User"
    end

    test "assigns current_user to conn on valid authentication", %{conn: conn} do
      conn =
        conn
        |> authenticate_superadmin()
        |> get("/api/admin/users")

      # If we get 200, it means current_user was assigned and is superadmin
      assert json_response(conn, 200)
    end

    test "creates user with unique firebase_uid per token", %{conn: conn} do
      conn |> authenticate("custom-uid-abc") |> get("/api/admin/users")

      user = Accounts.get_user_by_firebase_uid("custom-uid-abc")
      assert user != nil
      assert user.email == "custom-uid-abc@example.com"
    end
  end
end
