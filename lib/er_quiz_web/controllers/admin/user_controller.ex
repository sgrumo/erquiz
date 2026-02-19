defmodule ErQuizWeb.Admin.UserController do
  use ErQuizWeb, :controller

  alias ErQuiz.Accounts

  action_fallback ErQuizWeb.FallbackController

  @spec index(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def index(conn, _params) do
    users = Accounts.list_users()
    json(conn, %{data: Enum.map(users, &user_json/1)})
  end

  @spec show(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def show(conn, %{"id" => id}) do
    case Accounts.get_user(id) do
      nil -> {:error, :not_found}
      user -> json(conn, %{data: user_json(user)})
    end
  end

  @spec delete(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def delete(conn, %{"id" => id}) do
    with {:ok, user} <- Accounts.get_user_or_error(id),
         {:ok, _user} <- Accounts.delete_user(user) do
      send_resp(conn, :no_content, "")
    end
  end

  defp user_json(user) do
    %{
      id: user.id,
      firebase_uid: user.firebase_uid,
      email: user.email,
      name: user.name,
      role: user.role,
      inserted_at: user.inserted_at,
      updated_at: user.updated_at
    }
  end
end
