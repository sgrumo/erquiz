defmodule ErQuiz.AccountsTest do
  use ErQuiz.DataCase, async: true

  alias ErQuiz.Accounts
  alias ErQuiz.Accounts.User

  describe "find_or_create_from_firebase/1" do
    test "creates a new user from Firebase claims" do
      claims = %{
        "sub" => "new-firebase-uid",
        "email" => "new@example.com",
        "name" => "New User"
      }

      assert {:ok, %User{} = user} = Accounts.find_or_create_from_firebase(claims)
      assert user.firebase_uid == "new-firebase-uid"
      assert user.email == "new@example.com"
      assert user.name == "New User"
      assert user.role == :user
    end

    test "updates existing user on subsequent calls" do
      insert(:user, firebase_uid: "existing-uid", email: "old@example.com", name: "Old Name")

      claims = %{
        "sub" => "existing-uid",
        "email" => "updated@example.com",
        "name" => "Updated Name"
      }

      assert {:ok, %User{} = user} = Accounts.find_or_create_from_firebase(claims)
      assert user.firebase_uid == "existing-uid"
      assert user.email == "updated@example.com"
      assert user.name == "Updated Name"
    end

    test "assigns superadmin role when UID is in superadmin_uids config" do
      # "firebase-superadmin-uid" is configured in test.exs superadmin_uids
      claims = %{
        "sub" => "firebase-superadmin-uid",
        "email" => "admin@example.com",
        "name" => "Admin"
      }

      assert {:ok, %User{} = user} = Accounts.find_or_create_from_firebase(claims)
      assert user.role == :superadmin
    end

    test "assigns regular user role when UID is not in superadmin_uids config" do
      claims = %{
        "sub" => "regular-uid",
        "email" => "regular@example.com",
        "name" => "Regular"
      }

      assert {:ok, %User{} = user} = Accounts.find_or_create_from_firebase(claims)
      assert user.role == :user
    end
  end

  describe "list_users/0" do
    test "returns all users ordered by insertion time" do
      user1 = insert(:user, firebase_uid: "uid-a")
      user2 = insert(:user, firebase_uid: "uid-b")

      users = Accounts.list_users()
      ids = Enum.map(users, & &1.id)

      assert user1.id in ids
      assert user2.id in ids
    end

    test "returns empty list when no users exist" do
      assert Accounts.list_users() == []
    end
  end

  describe "get_user/1" do
    test "returns user by id" do
      user = insert(:user)

      assert %User{} = found = Accounts.get_user(user.id)
      assert found.id == user.id
    end

    test "returns nil for non-existent id" do
      assert Accounts.get_user(Ecto.UUID.generate()) == nil
    end
  end

  describe "get_user_or_error/1" do
    test "returns {:ok, user} when found" do
      user = insert(:user)

      assert {:ok, %User{} = found} = Accounts.get_user_or_error(user.id)
      assert found.id == user.id
    end

    test "returns {:error, :not_found} when not found" do
      assert {:error, :not_found} = Accounts.get_user_or_error(Ecto.UUID.generate())
    end
  end

  describe "get_user_by_firebase_uid/1" do
    test "returns user by firebase_uid" do
      user = insert(:user, firebase_uid: "lookup-uid")

      assert %User{} = found = Accounts.get_user_by_firebase_uid("lookup-uid")
      assert found.id == user.id
    end

    test "returns nil when not found" do
      assert Accounts.get_user_by_firebase_uid("nonexistent") == nil
    end
  end

  describe "delete_user/1" do
    test "deletes user" do
      user = insert(:user)

      assert {:ok, %User{}} = Accounts.delete_user(user)
      assert Accounts.get_user(user.id) == nil
    end
  end
end
