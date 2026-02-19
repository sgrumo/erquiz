defmodule ErQuiz.Accounts.User do
  @moduledoc false

  use Ecto.Schema
  import Ecto.Changeset

  @type role :: :user | :superadmin
  @type t :: %__MODULE__{
          id: Ecto.UUID.t() | nil,
          firebase_uid: String.t(),
          email: String.t() | nil,
          name: String.t() | nil,
          role: role(),
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  @roles [:user, :superadmin]

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "users" do
    field :firebase_uid, :string
    field :email, :string
    field :name, :string
    field :role, Ecto.Enum, values: [:user, :superadmin], default: :user

    timestamps(type: :utc_datetime)
  end

  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(user, attrs) do
    user
    |> cast(attrs, [:firebase_uid, :email, :name, :role])
    |> validate_required([:firebase_uid])
    |> validate_inclusion(:role, @roles)
    |> unique_constraint(:firebase_uid)
  end

  @spec superadmin?(t()) :: boolean()
  def superadmin?(%__MODULE__{role: :superadmin}), do: true
  def superadmin?(_), do: false
end
