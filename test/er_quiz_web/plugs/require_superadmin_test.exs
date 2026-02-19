defmodule ErQuizWeb.Plugs.RequireSuperadminTest do
  use ErQuizWeb.ConnCase, async: true

  describe "RequireSuperadmin plug" do
    test "returns 403 when authenticated user is not superadmin", %{conn: conn} do
      conn =
        conn
        |> authenticate()
        |> get("/api/admin/users")

      assert json_response(conn, 403) == %{"errors" => %{"detail" => "Forbidden"}}
    end

    test "allows access when authenticated user is superadmin", %{conn: conn} do
      conn =
        conn
        |> authenticate_superadmin()
        |> get("/api/admin/users")

      assert json_response(conn, 200)
    end

    test "returns 401 when no user is authenticated", %{conn: conn} do
      conn = get(conn, "/api/admin/users")

      assert json_response(conn, 401) == %{"errors" => %{"detail" => "Unauthorized"}}
    end
  end
end
