defmodule ErQuiz.Auth.Token do
  @moduledoc """
  Verifies Firebase ID tokens (JWTs).

  Validates the token signature against Firebase public keys,
  and checks standard claims (iss, aud, exp, sub).
  """

  alias ErQuiz.Auth.FirebaseKeyStore

  @type claims :: %{String.t() => term()}

  @spec verify(String.t()) :: {:ok, claims()} | ErQuiz.Errors.t()
  def verify(token) do
    with {:ok, header} <- peek_header(token),
         {:ok, kid} <- Map.fetch(header, "kid"),
         {:ok, jwk} <- FirebaseKeyStore.get_key(kid),
         signer <- Joken.Signer.create("RS256", jwk),
         {:ok, claims} <- Joken.verify(token, signer),
         :ok <- validate_claims(claims) do
      {:ok, claims}
    else
      _ -> {:error, :unauthorized}
    end
  end

  defp peek_header(token) do
    case Joken.peek_header(token) do
      {:ok, header} -> {:ok, header}
      {:error, _} -> {:error, :invalid_token}
    end
  end

  defp validate_claims(claims) do
    project_id = firebase_project_id()
    expected_iss = "https://securetoken.google.com/#{project_id}"
    now = DateTime.utc_now() |> DateTime.to_unix()

    cond do
      claims["iss"] != expected_iss -> {:error, :invalid_issuer}
      claims["aud"] != project_id -> {:error, :invalid_audience}
      claims["exp"] < now -> {:error, :token_expired}
      not is_binary(claims["sub"]) or claims["sub"] == "" -> {:error, :missing_subject}
      true -> :ok
    end
  end

  defp firebase_project_id do
    Application.get_env(:er_quiz, :firebase_project_id)
  end
end
