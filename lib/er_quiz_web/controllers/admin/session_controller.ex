defmodule ErQuizWeb.Admin.SessionController do
  @moduledoc "Handles admin authentication via Firebase tokens."

  use ErQuizWeb, :html_controller

  @spec new(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def new(conn, _params) do
    if get_session(conn, "auth_token") do
      redirect(conn, to: ~p"/admin")
    else
      render(conn, :new,
        layout: {ErQuizWeb.Layouts, :root},
        firebase_api_key: Application.get_env(:er_quiz, :firebase_api_key),
        firebase_project_id: Application.get_env(:er_quiz, :firebase_project_id)
      )
    end
  end

  @spec create(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def create(conn, %{"token" => token}) do
    case token_verifier().verify(token) do
      {:ok, _claims} ->
        conn
        |> put_session("auth_token", token)
        |> put_flash(:info, "Signed in successfully")
        |> redirect(to: ~p"/admin")

      {:error, _reason} ->
        conn
        |> put_flash(:error, "Invalid credentials. Please try again.")
        |> redirect(to: ~p"/admin/login")
    end
  end

  def create(conn, _params) do
    conn
    |> put_flash(:error, "Missing token")
    |> redirect(to: ~p"/admin/login")
  end

  @spec delete(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def delete(conn, _params) do
    conn
    |> clear_session()
    |> put_flash(:info, "Signed out")
    |> redirect(to: ~p"/admin/login")
  end

  defp token_verifier do
    Application.get_env(:er_quiz, :token_verifier, ErQuiz.Auth.Token)
  end
end
