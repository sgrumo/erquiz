# Script for populating the database. You can run it as:
#
#     mix run priv/repo/seeds.exs

alias ErQuiz.Accounts.User
alias ErQuiz.Repo

superadmin_uids = Application.get_env(:er_quiz, :superadmin_uids, [])

for uid <- superadmin_uids do
  case Repo.get_by(User, firebase_uid: uid) do
    nil ->
      %User{}
      |> User.changeset(%{firebase_uid: uid, role: :superadmin})
      |> Repo.insert!()

      IO.puts("Created superadmin user with Firebase UID: #{uid}")

    user ->
      user
      |> User.changeset(%{role: :superadmin})
      |> Repo.update!()

      IO.puts("Updated existing user to superadmin: #{uid}")
  end
end

if superadmin_uids == [] do
  IO.puts("No superadmin UIDs configured. Set SUPERADMIN_UIDS env var to seed superadmin users.")
end
