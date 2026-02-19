defmodule ErQuizWeb.Plugs.RequireSuperadmin do
  @moduledoc """
  Plug that ensures the current user has the `:superadmin` role.

  Must be used after `RequireAuth` in the pipeline (relies on `:current_user` assign).
  Returns 403 if the user is not a superadmin.
  """

  @behaviour Plug

  import Phoenix.Controller, only: [put_view: 2, render: 2]
  import Plug.Conn

  alias ErQuiz.Accounts.User
  alias ErQuizWeb.ErrorJSON

  @spec init(keyword()) :: keyword()
  def init(opts), do: opts

  @spec call(Plug.Conn.t(), keyword()) :: Plug.Conn.t()
  def call(%{assigns: %{current_user: user}} = conn, _opts) do
    if User.superadmin?(user) do
      conn
    else
      conn
      |> put_status(403)
      |> put_view(json: ErrorJSON)
      |> render("403.json")
      |> halt()
    end
  end

  def call(conn, _opts) do
    conn
    |> put_status(401)
    |> put_view(json: ErrorJSON)
    |> render("401.json")
    |> halt()
  end
end
