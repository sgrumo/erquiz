defmodule ErQuiz.QuizzesTest do
  use ErQuiz.DataCase, async: true

  alias ErQuiz.Quizzes
  alias ErQuiz.Quizzes.Quiz

  describe "list_quizzes_for_user/1" do
    test "returns quizzes for the given user" do
      user = insert(:user)
      quiz1 = insert(:quiz, user: user, title: "First")
      quiz2 = insert(:quiz, user: user, title: "Second")

      quizzes = Quizzes.list_quizzes_for_user(user.id)
      ids = Enum.map(quizzes, & &1.id)

      assert length(quizzes) == 2
      assert quiz1.id in ids
      assert quiz2.id in ids
    end

    test "does not return quizzes from other users" do
      user_a = insert(:user)
      user_b = insert(:user)
      insert(:quiz, user: user_a)
      insert(:quiz, user: user_b)

      quizzes = Quizzes.list_quizzes_for_user(user_a.id)

      assert length(quizzes) == 1
      assert hd(quizzes).user_id == user_a.id
    end

    test "returns empty list when user has no quizzes" do
      user = insert(:user)

      assert Quizzes.list_quizzes_for_user(user.id) == []
    end
  end

  describe "get_quiz_for_user/2" do
    test "returns quiz scoped to user" do
      user = insert(:user)
      quiz = insert(:quiz, user: user)

      assert %Quiz{} = found = Quizzes.get_quiz_for_user(quiz.id, user.id)
      assert found.id == quiz.id
    end

    test "returns nil when quiz belongs to another user" do
      user_a = insert(:user)
      user_b = insert(:user)
      quiz = insert(:quiz, user: user_a)

      assert Quizzes.get_quiz_for_user(quiz.id, user_b.id) == nil
    end

    test "returns nil for non-existent quiz" do
      user = insert(:user)

      assert Quizzes.get_quiz_for_user(Ecto.UUID.generate(), user.id) == nil
    end
  end

  describe "get_quiz_for_user!/2" do
    test "returns {:ok, quiz} when found and owned by user" do
      user = insert(:user)
      quiz = insert(:quiz, user: user)

      assert {:ok, %Quiz{} = found} = Quizzes.get_quiz_for_user!(quiz.id, user.id)
      assert found.id == quiz.id
    end

    test "returns {:error, :not_found} when quiz belongs to another user" do
      user_a = insert(:user)
      user_b = insert(:user)
      quiz = insert(:quiz, user: user_a)

      assert {:error, :not_found} = Quizzes.get_quiz_for_user!(quiz.id, user_b.id)
    end

    test "returns {:error, :not_found} for non-existent quiz" do
      user = insert(:user)

      assert {:error, :not_found} = Quizzes.get_quiz_for_user!(Ecto.UUID.generate(), user.id)
    end
  end

  describe "create_quiz/2" do
    test "creates quiz with valid attrs" do
      user = insert(:user)

      assert {:ok, %Quiz{} = quiz} =
               Quizzes.create_quiz(user, %{title: "My Quiz", description: "A description"})

      assert quiz.title == "My Quiz"
      assert quiz.description == "A description"
      assert quiz.user_id == user.id
    end

    test "creates quiz without description" do
      user = insert(:user)

      assert {:ok, %Quiz{} = quiz} = Quizzes.create_quiz(user, %{title: "No Description"})
      assert quiz.description == nil
    end

    test "returns error when title is missing" do
      user = insert(:user)

      assert {:error, :unprocessable_entity, errors} = Quizzes.create_quiz(user, %{})
      assert errors[:title] != nil
    end
  end

  describe "update_quiz/2" do
    test "updates quiz with valid attrs" do
      quiz = insert(:quiz, title: "Old Title")

      assert {:ok, %Quiz{} = updated} = Quizzes.update_quiz(quiz, %{title: "New Title"})
      assert updated.title == "New Title"
    end

    test "returns error when title is set to blank" do
      quiz = insert(:quiz)

      assert {:error, :unprocessable_entity, errors} = Quizzes.update_quiz(quiz, %{title: ""})
      assert errors[:title] != nil
    end
  end

  describe "delete_quiz/1" do
    test "deletes quiz" do
      user = insert(:user)
      quiz = insert(:quiz, user: user)

      assert {:ok, %Quiz{}} = Quizzes.delete_quiz(quiz)
      assert Quizzes.get_quiz_for_user(quiz.id, user.id) == nil
    end
  end
end
