defmodule ErQuiz.Quizzes.QuestionTest do
  use ErQuiz.DataCase, async: true

  alias ErQuiz.Quizzes.Question

  @valid_answers [
    %{text: "Answer A", is_correct: true, position: 0},
    %{text: "Answer B", is_correct: false, position: 1}
  ]

  describe "changeset/2" do
    test "valid with text and 2 answers" do
      changeset = Question.changeset(%Question{}, %{text: "What?", answers: @valid_answers})

      assert changeset.valid?
    end

    test "invalid without text" do
      changeset = Question.changeset(%Question{}, %{answers: @valid_answers})

      refute changeset.valid?
      assert errors_on(changeset).text != nil
    end

    test "invalid with fewer than 2 answers" do
      changeset =
        Question.changeset(%Question{}, %{
          text: "What?",
          answers: [%{text: "Only one", is_correct: true}]
        })

      refute changeset.valid?
      assert errors_on(changeset).answers != nil
    end

    test "invalid with more than 6 answers" do
      answers =
        for i <- 1..7 do
          %{text: "Answer #{i}", is_correct: i == 1, position: i}
        end

      changeset = Question.changeset(%Question{}, %{text: "What?", answers: answers})

      refute changeset.valid?
      assert errors_on(changeset).answers != nil
    end

    test "valid with 6 answers" do
      answers =
        for i <- 1..6 do
          %{text: "Answer #{i}", is_correct: i == 1, position: i}
        end

      changeset = Question.changeset(%Question{}, %{text: "What?", answers: answers})

      assert changeset.valid?
    end

    test "invalid with 0 answers" do
      changeset = Question.changeset(%Question{}, %{text: "What?", answers: []})

      refute changeset.valid?
    end

    test "defaults type to multiple_choice" do
      changeset = Question.changeset(%Question{}, %{text: "What?", answers: @valid_answers})

      assert get_field(changeset, :type) == "multiple_choice"
    end
  end
end
