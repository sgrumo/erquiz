defmodule ErQuiz.Auth.TokenMock do
  @moduledoc "Mock token verifier for tests."

  @spec verify(String.t()) :: {:ok, map()} | {:error, :unauthorized}
  def verify("valid_token") do
    {:ok,
     %{
       "sub" => "firebase-uid-123",
       "email" => "test@example.com",
       "name" => "Test User",
       "iss" => "https://securetoken.google.com/er-quiz-test",
       "aud" => "er-quiz-test"
     }}
  end

  def verify("superadmin_token") do
    {:ok,
     %{
       "sub" => "firebase-superadmin-uid",
       "email" => "admin@example.com",
       "name" => "Super Admin",
       "iss" => "https://securetoken.google.com/er-quiz-test",
       "aud" => "er-quiz-test"
     }}
  end

  def verify("valid_token:" <> uid) do
    {:ok,
     %{
       "sub" => uid,
       "email" => "#{uid}@example.com",
       "name" => "User #{uid}",
       "iss" => "https://securetoken.google.com/er-quiz-test",
       "aud" => "er-quiz-test"
     }}
  end

  def verify(_), do: {:error, :unauthorized}
end
