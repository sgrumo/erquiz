defmodule ErQuizWeb.Plugs.RequireAuth do
  @moduledoc """
  Plug that extracts and verifies Firebase JWT from the Authorization header.

  On success, assigns `:current_user` to the conn.
  On failure, halts the conn with a 401 response.
  """

  @behaviour Plug

  import Plug.Conn

  @spec init(keyword()) :: keyword()
  def init(opts), do: opts

  @spec call(Plug.Conn.t(), keyword()) :: Plug.Conn.t()
  def call(conn, _opts) do
    with {:ok, token} <- extract_token(conn),
         {:ok, claims} <- token_verifier().verify(token),
         {:ok, user} <- ErQuiz.Accounts.find_or_create_from_firebase(claims) do
      assign(conn, :current_user, user)
    else
      _ ->
        conn
        |> put_status(401)
        |> Phoenix.Controller.put_view(json: ErQuizWeb.ErrorJSON)
        |> Phoenix.Controller.render("401.json")
        |> halt()
    end
  end

  defp extract_token(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token] -> {:ok, token}
      _ -> {:error, :missing_token}
    end
  end

  defp token_verifier do
    Application.get_env(:er_quiz, :token_verifier, ErQuiz.Auth.Token)
  end
end
