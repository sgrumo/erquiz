defmodule ErQuizWeb.Admin.UserControllerTest do
  use ErQuizWeb.ConnCase, async: true

  alias ErQuiz.Accounts

  describe "GET /api/admin/users" do
    test "returns 401 without authentication", %{conn: conn} do
      conn = get(conn, "/api/admin/users")

      assert json_response(conn, 401)
    end

    test "returns 403 for non-superadmin user", %{conn: conn} do
      conn =
        conn
        |> authenticate()
        |> get("/api/admin/users")

      assert json_response(conn, 403)
    end

    test "returns list of users for superadmin", %{conn: conn} do
      user1 = insert(:user, firebase_uid: "uid-1", email: "one@example.com")
      user2 = insert(:user, firebase_uid: "uid-2", email: "two@example.com")

      conn =
        conn
        |> authenticate_superadmin()
        |> get("/api/admin/users")

      response = json_response(conn, 200)
      ids = Enum.map(response["data"], & &1["id"])

      # Includes the two inserted users plus the superadmin created by authenticate_superadmin
      assert user1.id in ids
      assert user2.id in ids
    end

    test "returns user fields in response", %{conn: conn} do
      insert(:user,
        firebase_uid: "uid-fields",
        email: "fields@example.com",
        name: "Field User",
        role: :user
      )

      conn =
        conn
        |> authenticate_superadmin()
        |> get("/api/admin/users")

      response = json_response(conn, 200)
      user_data = Enum.find(response["data"], &(&1["firebase_uid"] == "uid-fields"))

      assert user_data["email"] == "fields@example.com"
      assert user_data["name"] == "Field User"
      assert user_data["role"] == "user"
      assert user_data["id"]
      assert user_data["inserted_at"]
      assert user_data["updated_at"]
    end
  end

  describe "GET /api/admin/users/:id" do
    test "returns 401 without authentication", %{conn: conn} do
      user = insert(:user)

      conn = get(conn, "/api/admin/users/#{user.id}")

      assert json_response(conn, 401)
    end

    test "returns 403 for non-superadmin user", %{conn: conn} do
      user = insert(:user)

      conn =
        conn
        |> authenticate()
        |> get("/api/admin/users/#{user.id}")

      assert json_response(conn, 403)
    end

    test "returns user by id for superadmin", %{conn: conn} do
      user = insert(:user, firebase_uid: "uid-show", email: "show@example.com", name: "Show User")

      conn =
        conn
        |> authenticate_superadmin()
        |> get("/api/admin/users/#{user.id}")

      response = json_response(conn, 200)

      assert response["data"]["id"] == user.id
      assert response["data"]["email"] == "show@example.com"
      assert response["data"]["name"] == "Show User"
      assert response["data"]["firebase_uid"] == "uid-show"
    end

    test "returns 404 for non-existent user", %{conn: conn} do
      conn =
        conn
        |> authenticate_superadmin()
        |> get("/api/admin/users/#{Ecto.UUID.generate()}")

      assert json_response(conn, 404)
    end
  end

  describe "DELETE /api/admin/users/:id" do
    test "returns 401 without authentication", %{conn: conn} do
      user = insert(:user)

      conn = delete(conn, "/api/admin/users/#{user.id}")

      assert json_response(conn, 401)
    end

    test "returns 403 for non-superadmin user", %{conn: conn} do
      user = insert(:user)

      conn =
        conn
        |> authenticate()
        |> delete("/api/admin/users/#{user.id}")

      assert json_response(conn, 403)
    end

    test "deletes user for superadmin", %{conn: conn} do
      user = insert(:user, firebase_uid: "uid-delete")

      conn =
        conn
        |> authenticate_superadmin()
        |> delete("/api/admin/users/#{user.id}")

      assert response(conn, 204)
      assert Accounts.get_user(user.id) == nil
    end

    test "returns 404 when deleting non-existent user", %{conn: conn} do
      conn =
        conn
        |> authenticate_superadmin()
        |> delete("/api/admin/users/#{Ecto.UUID.generate()}")

      assert json_response(conn, 404)
    end
  end
end
