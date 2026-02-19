defmodule ErQuizWeb.ConnCase do
  @moduledoc """
  This module defines the test case to be used by
  tests that require setting up a connection.

  Such tests rely on `Phoenix.ConnTest` and also
  import other functionality to make it easier
  to build common data structures and query the data layer.

  Finally, if the test case interacts with the database,
  we enable the SQL sandbox, so changes done to the database
  are reverted at the end of every test. If you are using
  PostgreSQL, you can even run database tests asynchronously
  by setting `use ErQuizWeb.ConnCase, async: true`, although
  this option is not recommended for other databases.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      # The default endpoint for testing
      @endpoint ErQuizWeb.Endpoint

      use ErQuizWeb, :verified_routes

      # Import conveniences for testing with connections
      import Plug.Conn
      import Phoenix.ConnTest
      import ErQuizWeb.ConnCase
      import ErQuiz.Factory
    end
  end

  setup tags do
    ErQuiz.DataCase.setup_sandbox(tags)
    {:ok, conn: Phoenix.ConnTest.build_conn()}
  end

  @doc "Adds a valid Firebase auth header to the connection."
  @spec authenticate(Plug.Conn.t(), String.t()) :: Plug.Conn.t()
  def authenticate(conn, uid \\ "firebase-uid-123") do
    token = if uid == "firebase-uid-123", do: "valid_token", else: "valid_token:#{uid}"
    Plug.Conn.put_req_header(conn, "authorization", "Bearer #{token}")
  end

  @doc "Adds a superadmin Firebase auth header to the connection."
  @spec authenticate_superadmin(Plug.Conn.t()) :: Plug.Conn.t()
  def authenticate_superadmin(conn) do
    Plug.Conn.put_req_header(conn, "authorization", "Bearer superadmin_token")
  end
end
