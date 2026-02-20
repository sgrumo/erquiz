defmodule ErQuiz.QuizzesQuestionsTest do
  use ErQuiz.DataCase, async: true

  alias ErQuiz.Quizzes
  alias ErQuiz.Quizzes.Question

  @valid_answers [
    %{"text" => "Paris", "is_correct" => true, "position" => 0},
    %{"text" => "London", "is_correct" => false, "position" => 1}
  ]

  describe "list_questions/1" do
    test "returns questions for the given quiz with answers preloaded" do
      quiz = insert(:quiz)
      q = insert(:question, quiz: quiz, position: 0)
      insert(:answer, question: q, text: "A1", is_correct: true)
      insert(:answer, question: q, text: "A2", is_correct: false)

      questions = Quizzes.list_questions(quiz.id)

      assert length(questions) == 1
      assert hd(questions).id == q.id
      assert length(hd(questions).answers) == 2
    end

    test "does not return questions from other quizzes" do
      quiz_a = insert(:quiz)
      quiz_b = insert(:quiz)
      insert(:question, quiz: quiz_a)
      insert(:question, quiz: quiz_b)

      questions = Quizzes.list_questions(quiz_a.id)

      assert length(questions) == 1
      assert hd(questions).quiz_id == quiz_a.id
    end

    test "returns empty list when quiz has no questions" do
      quiz = insert(:quiz)

      assert Quizzes.list_questions(quiz.id) == []
    end
  end

  describe "get_question/2" do
    test "returns question scoped to quiz with answers" do
      quiz = insert(:quiz)
      q = insert(:question, quiz: quiz)
      insert(:answer, question: q, text: "A1")

      found = Quizzes.get_question(q.id, quiz.id)

      assert found.id == q.id
      assert length(found.answers) == 1
    end

    test "returns nil when question belongs to another quiz" do
      quiz_a = insert(:quiz)
      quiz_b = insert(:quiz)
      q = insert(:question, quiz: quiz_a)

      assert Quizzes.get_question(q.id, quiz_b.id) == nil
    end
  end

  describe "get_question!/2" do
    test "returns {:ok, question} when found" do
      quiz = insert(:quiz)
      q = insert(:question, quiz: quiz)

      assert {:ok, %Question{}} = Quizzes.get_question!(q.id, quiz.id)
    end

    test "returns {:error, :not_found} when not found" do
      quiz = insert(:quiz)

      assert {:error, :not_found} = Quizzes.get_question!(Ecto.UUID.generate(), quiz.id)
    end
  end

  describe "create_question/2" do
    test "creates question with nested answers" do
      quiz = insert(:quiz)

      attrs = %{
        "text" => "What is the capital of France?",
        "position" => 0,
        "answers" => @valid_answers
      }

      assert {:ok, %Question{} = q} = Quizzes.create_question(quiz, attrs)
      assert q.text == "What is the capital of France?"
      assert q.type == "multiple_choice"
      assert q.quiz_id == quiz.id
      assert length(q.answers) == 2
    end

    test "returns error when text is missing" do
      quiz = insert(:quiz)

      assert {:error, :unprocessable_entity, errors} =
               Quizzes.create_question(quiz, %{"answers" => @valid_answers})

      assert errors[:text] != nil
    end

    test "returns error when fewer than 2 answers" do
      quiz = insert(:quiz)

      attrs = %{
        "text" => "What?",
        "answers" => [%{"text" => "Only one", "is_correct" => true}]
      }

      assert {:error, :unprocessable_entity, errors} = Quizzes.create_question(quiz, attrs)
      assert errors[:answers] != nil
    end
  end

  describe "update_question/2" do
    test "updates question text" do
      quiz = insert(:quiz)
      q = insert(:question, quiz: quiz)
      insert(:answer, question: q, text: "A1", is_correct: true)
      insert(:answer, question: q, text: "A2", is_correct: false)

      # Reload to get answers preloaded
      q = Quizzes.get_question(q.id, quiz.id)

      assert {:ok, %Question{} = updated} = Quizzes.update_question(q, %{"text" => "Updated?"})
      assert updated.text == "Updated?"
    end

    test "replaces answers on update" do
      quiz = insert(:quiz)
      q = insert(:question, quiz: quiz)
      insert(:answer, question: q, text: "Old A", is_correct: true)
      insert(:answer, question: q, text: "Old B", is_correct: false)

      q = Quizzes.get_question(q.id, quiz.id)

      new_answers = [
        %{"text" => "New A", "is_correct" => true, "position" => 0},
        %{"text" => "New B", "is_correct" => false, "position" => 1},
        %{"text" => "New C", "is_correct" => false, "position" => 2}
      ]

      assert {:ok, %Question{} = updated} =
               Quizzes.update_question(q, %{"answers" => new_answers})

      assert length(updated.answers) == 3
      texts = Enum.map(updated.answers, & &1.text)
      assert "New A" in texts
      assert "New B" in texts
      assert "New C" in texts
    end
  end

  describe "delete_question/1" do
    test "deletes question" do
      quiz = insert(:quiz)
      q = insert(:question, quiz: quiz)

      assert {:ok, %Question{}} = Quizzes.delete_question(q)
      assert Quizzes.get_question(q.id, quiz.id) == nil
    end
  end
end
