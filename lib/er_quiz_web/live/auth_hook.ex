defmodule ErQuizWeb.Live.AuthHook do
  @moduledoc "LiveView on_mount hook for admin authentication."

  import Phoenix.LiveView
  import Phoenix.Component

  @spec on_mount(atom(), map(), map(), Phoenix.LiveView.Socket.t()) ::
          {:cont, Phoenix.LiveView.Socket.t()} | {:halt, Phoenix.LiveView.Socket.t()}
  def on_mount(:default, _params, session, socket) do
    token = session["auth_token"]

    with {:ok, token} when is_binary(token) <- {:ok, token},
         {:ok, claims} <- token_verifier().verify(token),
         {:ok, user} <- ErQuiz.Accounts.find_or_create_from_firebase(claims) do
      {:cont, assign(socket, :current_user, user)}
    else
      _ ->
        {:halt,
         socket
         |> put_flash(:error, "Please sign in to access the admin area")
         |> redirect(to: "/admin/login")}
    end
  end

  defp token_verifier do
    Application.get_env(:er_quiz, :token_verifier, ErQuiz.Auth.Token)
  end
end
