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

  def question_factory do
    %ErQuiz.Quizzes.Question{
      text: sequence(:question_text, &"Question #{&1}?"),
      type: "multiple_choice",
      position: 0,
      quiz: build(:quiz)
    }
  end

  def answer_factory do
    %ErQuiz.Quizzes.Answer{
      text: sequence(:answer_text, &"Answer #{&1}"),
      is_correct: false,
      position: 0,
      question: build(:question)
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
