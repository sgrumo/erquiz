defmodule ErQuizWeb.QuestionControllerTest do
  use ErQuizWeb.ConnCase, async: true

  @valid_answers [
    %{"text" => "Paris", "is_correct" => true, "position" => 0},
    %{"text" => "London", "is_correct" => false, "position" => 1}
  ]

  defp setup_quiz(_context) do
    user = insert(:user, firebase_uid: "firebase-uid-123")
    quiz = insert(:quiz, user: user)
    %{user: user, quiz: quiz}
  end

  defp setup_question(%{quiz: quiz}) do
    question = insert(:question, quiz: quiz, text: "Capital of France?")
    insert(:answer, question: question, text: "Paris", is_correct: true, position: 0)
    insert(:answer, question: question, text: "London", is_correct: false, position: 1)
    %{question: question}
  end

  describe "GET /api/quizzes/:quiz_id/questions" do
    setup [:setup_quiz]

    test "returns 401 without authentication", %{conn: conn, quiz: quiz} do
      conn = get(conn, "/api/quizzes/#{quiz.id}/questions")

      assert json_response(conn, 401)
    end

    test "returns questions for the quiz", %{conn: conn, quiz: quiz} do
      setup_question(%{quiz: quiz})

      conn =
        conn
        |> authenticate()
        |> get("/api/quizzes/#{quiz.id}/questions")

      response = json_response(conn, 200)

      assert length(response["data"]) == 1
      question = hd(response["data"])
      assert question["text"] == "Capital of France?"
      assert length(question["answers"]) == 2
    end

    test "returns 404 for another user's quiz", %{conn: conn} do
      other_user = insert(:user)
      other_quiz = insert(:quiz, user: other_user)

      conn =
        conn
        |> authenticate()
        |> get("/api/quizzes/#{other_quiz.id}/questions")

      assert json_response(conn, 404)
    end
  end

  describe "GET /api/quizzes/:quiz_id/questions/:id" do
    setup [:setup_quiz]

    test "returns question with answers", %{conn: conn, quiz: quiz} do
      %{question: question} = setup_question(%{quiz: quiz})

      conn =
        conn
        |> authenticate()
        |> get("/api/quizzes/#{quiz.id}/questions/#{question.id}")

      response = json_response(conn, 200)

      assert response["data"]["id"] == question.id
      assert response["data"]["text"] == "Capital of France?"
      assert response["data"]["type"] == "multiple_choice"
      assert length(response["data"]["answers"]) == 2
    end

    test "returns 404 for non-existent question", %{conn: conn, quiz: quiz} do
      conn =
        conn
        |> authenticate()
        |> get("/api/quizzes/#{quiz.id}/questions/#{Ecto.UUID.generate()}")

      assert json_response(conn, 404)
    end

    test "returns 404 for another user's quiz", %{conn: conn} do
      other_user = insert(:user)
      other_quiz = insert(:quiz, user: other_user)
      question = insert(:question, quiz: other_quiz)

      conn =
        conn
        |> authenticate()
        |> get("/api/quizzes/#{other_quiz.id}/questions/#{question.id}")

      assert json_response(conn, 404)
    end
  end

  describe "POST /api/quizzes/:quiz_id/questions" do
    setup [:setup_quiz]

    test "returns 401 without authentication", %{conn: conn, quiz: quiz} do
      conn = post(conn, "/api/quizzes/#{quiz.id}/questions", %{question: %{text: "What?"}})

      assert json_response(conn, 401)
    end

    test "creates question with answers", %{conn: conn, quiz: quiz} do
      params = %{
        question: %{
          text: "What is 2+2?",
          position: 0,
          answers: @valid_answers
        }
      }

      conn =
        conn
        |> authenticate()
        |> post("/api/quizzes/#{quiz.id}/questions", params)

      response = json_response(conn, 201)

      assert response["data"]["text"] == "What is 2+2?"
      assert response["data"]["type"] == "multiple_choice"
      assert length(response["data"]["answers"]) == 2
    end

    test "returns 422 without text", %{conn: conn, quiz: quiz} do
      params = %{question: %{answers: @valid_answers}}

      conn =
        conn
        |> authenticate()
        |> post("/api/quizzes/#{quiz.id}/questions", params)

      assert json_response(conn, 422)
    end

    test "returns 422 with fewer than 2 answers", %{conn: conn, quiz: quiz} do
      params = %{
        question: %{
          text: "What?",
          answers: [%{text: "Only one", is_correct: true}]
        }
      }

      conn =
        conn
        |> authenticate()
        |> post("/api/quizzes/#{quiz.id}/questions", params)

      assert json_response(conn, 422)
    end

    test "returns 422 with more than 6 answers", %{conn: conn, quiz: quiz} do
      answers = for i <- 1..7, do: %{text: "Answer #{i}", is_correct: i == 1}

      params = %{question: %{text: "What?", answers: answers}}

      conn =
        conn
        |> authenticate()
        |> post("/api/quizzes/#{quiz.id}/questions", params)

      assert json_response(conn, 422)
    end

    test "returns 404 for another user's quiz", %{conn: conn} do
      other_user = insert(:user)
      other_quiz = insert(:quiz, user: other_user)

      params = %{question: %{text: "What?", answers: @valid_answers}}

      conn =
        conn
        |> authenticate()
        |> post("/api/quizzes/#{other_quiz.id}/questions", params)

      assert json_response(conn, 404)
    end
  end

  describe "PUT /api/quizzes/:quiz_id/questions/:id" do
    setup [:setup_quiz]

    test "updates question text", %{conn: conn, quiz: quiz} do
      %{question: question} = setup_question(%{quiz: quiz})

      conn =
        conn
        |> authenticate()
        |> put("/api/quizzes/#{quiz.id}/questions/#{question.id}", %{
          question: %{text: "Updated?"}
        })

      response = json_response(conn, 200)

      assert response["data"]["text"] == "Updated?"
    end

    test "returns 404 for another user's quiz", %{conn: conn} do
      other_user = insert(:user)
      other_quiz = insert(:quiz, user: other_user)
      question = insert(:question, quiz: other_quiz)

      conn =
        conn
        |> authenticate()
        |> put("/api/quizzes/#{other_quiz.id}/questions/#{question.id}", %{
          question: %{text: "Hacked?"}
        })

      assert json_response(conn, 404)
    end

    test "returns 422 with invalid params", %{conn: conn, quiz: quiz} do
      %{question: question} = setup_question(%{quiz: quiz})

      conn =
        conn
        |> authenticate()
        |> put("/api/quizzes/#{quiz.id}/questions/#{question.id}", %{
          question: %{text: ""}
        })

      assert json_response(conn, 422)
    end
  end

  describe "DELETE /api/quizzes/:quiz_id/questions/:id" do
    setup [:setup_quiz]

    test "deletes question", %{conn: conn, quiz: quiz} do
      %{question: question} = setup_question(%{quiz: quiz})

      conn =
        conn
        |> authenticate()
        |> delete("/api/quizzes/#{quiz.id}/questions/#{question.id}")

      assert response(conn, 204)
    end

    test "returns 404 for another user's quiz", %{conn: conn} do
      other_user = insert(:user)
      other_quiz = insert(:quiz, user: other_user)
      question = insert(:question, quiz: other_quiz)

      conn =
        conn
        |> authenticate()
        |> delete("/api/quizzes/#{other_quiz.id}/questions/#{question.id}")

      assert json_response(conn, 404)
    end

    test "returns 404 for non-existent question", %{conn: conn, quiz: quiz} do
      conn =
        conn
        |> authenticate()
        |> delete("/api/quizzes/#{quiz.id}/questions/#{Ecto.UUID.generate()}")

      assert json_response(conn, 404)
    end
  end
end
