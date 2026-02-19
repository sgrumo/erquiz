defmodule ErQuiz.Accounts do
  @moduledoc "User account management."

  import Ecto.Query

  alias ErQuiz.Accounts.User
  alias ErQuiz.Repo

  @spec list_users :: [User.t()]
  def list_users do
    User |> order_by(asc: :inserted_at) |> Repo.all()
  end

  @spec get_user(Ecto.UUID.t()) :: User.t() | nil
  def get_user(id), do: Repo.get(User, id)

  @spec get_user_or_error(Ecto.UUID.t()) :: {:ok, User.t()} | ErQuiz.Errors.t()
  def get_user_or_error(id) do
    case get_user(id) do
      nil -> {:error, :not_found}
      user -> {:ok, user}
    end
  end

  @spec get_user_by_firebase_uid(String.t()) :: User.t() | nil
  def get_user_by_firebase_uid(firebase_uid) do
    Repo.get_by(User, firebase_uid: firebase_uid)
  end

  @spec delete_user(User.t()) :: {:ok, User.t()} | ErQuiz.Errors.t()
  def delete_user(%User{} = user) do
    Repo.delete(user)
  end

  @spec find_or_create_from_firebase(map()) :: {:ok, User.t()} | ErQuiz.Errors.t()
  def find_or_create_from_firebase(claims) do
    firebase_uid = claims["sub"]

    attrs = %{
      firebase_uid: firebase_uid,
      email: claims["email"],
      name: claims["name"],
      role: resolve_role(firebase_uid)
    }

    case get_user_by_firebase_uid(firebase_uid) do
      nil ->
        %User{}
        |> User.changeset(attrs)
        |> Repo.insert()

      user ->
        user
        |> User.changeset(attrs)
        |> Repo.update()
    end
  end

  defp resolve_role(firebase_uid) do
    if firebase_uid in superadmin_uids(), do: :superadmin, else: :user
  end

  defp superadmin_uids do
    Application.get_env(:er_quiz, :superadmin_uids, [])
  end
end
