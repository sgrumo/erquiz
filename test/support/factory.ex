defmodule ErQuiz.Factory do
  use ExMachina.Ecto, repo: ErQuiz.Repo

  def user_factory do
    %ErQuiz.Accounts.User{
      firebase_uid: "firebase-#{sequence(:firebase_uid, &to_string/1)}",
      email: sequence(:email, &"user-#{&1}@example.com"),
      name: "Test User",
      role: :user
    }
  end

  def quiz_factory do
    %ErQuiz.Quizzes.Quiz{
      title: sequence(:quiz_title, &"Quiz #{&1}"),
      description: "A test quiz description",
      user: build(:user)
    }
  end

  def superadmin_factory do
    %ErQuiz.Accounts.User{
      firebase_uid: "firebase-admin-#{sequence(:firebase_admin_uid, &to_string/1)}",
      email: sequence(:admin_email, &"admin-#{&1}@example.com"),
      name: "Super Admin",
      role: :superadmin
    }
  end
end
