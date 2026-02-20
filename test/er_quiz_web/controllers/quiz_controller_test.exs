defmodule ErQuizWeb.QuizControllerTest do
  use ErQuizWeb.ConnCase, async: true

  describe "GET /api/quizzes" do
    test "returns 401 without authentication", %{conn: conn} do
      conn = get(conn, "/api/quizzes")

      assert json_response(conn, 401)
    end

    test "returns only the authenticated user's quizzes", %{conn: conn} do
      user = insert(:user, firebase_uid: "firebase-uid-123")
      quiz = insert(:quiz, user: user, title: "My Quiz")
      other_user = insert(:user)
      insert(:quiz, user: other_user, title: "Other Quiz")

      conn =
        conn
        |> authenticate()
        |> get("/api/quizzes")

      response = json_response(conn, 200)

      assert length(response["data"]) == 1
      assert hd(response["data"])["id"] == quiz.id
      assert hd(response["data"])["title"] == "My Quiz"
    end

    test "returns empty list when user has no quizzes", %{conn: conn} do
      insert(:user, firebase_uid: "firebase-uid-123")

      conn =
        conn
        |> authenticate()
        |> get("/api/quizzes")

      assert json_response(conn, 200) == %{"data" => []}
    end
  end

  describe "GET /api/quizzes/:id" do
    test "returns 401 without authentication", %{conn: conn} do
      quiz = insert(:quiz)

      conn = get(conn, "/api/quizzes/#{quiz.id}")

      assert json_response(conn, 401)
    end

    test "returns quiz with questions and answers", %{conn: conn} do
      user = insert(:user, firebase_uid: "firebase-uid-123")
      quiz = insert(:quiz, user: user, title: "My Quiz", description: "Desc")
      question = insert(:question, quiz: quiz, text: "Q1")
      insert(:answer, question: question, text: "A1", is_correct: true)
      insert(:answer, question: question, text: "A2", is_correct: false)

      conn =
        conn
        |> authenticate()
        |> get("/api/quizzes/#{quiz.id}")

      response = json_response(conn, 200)

      assert response["data"]["id"] == quiz.id
      assert response["data"]["title"] == "My Quiz"
      assert response["data"]["description"] == "Desc"
      assert response["data"]["user_id"] == user.id
      assert response["data"]["inserted_at"]
      assert response["data"]["updated_at"]
      assert length(response["data"]["questions"]) == 1
      assert hd(response["data"]["questions"])["text"] == "Q1"
      assert length(hd(response["data"]["questions"])["answers"]) == 2
    end

    test "returns 404 for quiz owned by another user", %{conn: conn} do
      insert(:user, firebase_uid: "firebase-uid-123")
      other_user = insert(:user)
      quiz = insert(:quiz, user: other_user)

      conn =
        conn
        |> authenticate()
        |> get("/api/quizzes/#{quiz.id}")

      assert json_response(conn, 404)
    end

    test "returns 404 for non-existent quiz", %{conn: conn} do
      insert(:user, firebase_uid: "firebase-uid-123")

      conn =
        conn
        |> authenticate()
        |> get("/api/quizzes/#{Ecto.UUID.generate()}")

      assert json_response(conn, 404)
    end
  end

  describe "POST /api/quizzes" do
    test "returns 401 without authentication", %{conn: conn} do
      conn = post(conn, "/api/quizzes", %{quiz: %{title: "Test"}})

      assert json_response(conn, 401)
    end

    test "creates quiz with valid params", %{conn: conn} do
      insert(:user, firebase_uid: "firebase-uid-123")

      conn =
        conn
        |> authenticate()
        |> post("/api/quizzes", %{quiz: %{title: "New Quiz", description: "A quiz"}})

      response = json_response(conn, 201)

      assert response["data"]["title"] == "New Quiz"
      assert response["data"]["description"] == "A quiz"
      assert response["data"]["id"]
    end

    test "returns 422 with invalid params", %{conn: conn} do
      insert(:user, firebase_uid: "firebase-uid-123")

      conn =
        conn
        |> authenticate()
        |> post("/api/quizzes", %{quiz: %{}})

      response = json_response(conn, 422)

      assert response["errors"]["detail"]["title"] != nil
    end
  end

  describe "PUT /api/quizzes/:id" do
    test "returns 401 without authentication", %{conn: conn} do
      quiz = insert(:quiz)

      conn = put(conn, "/api/quizzes/#{quiz.id}", %{quiz: %{title: "Updated"}})

      assert json_response(conn, 401)
    end

    test "updates quiz owned by authenticated user", %{conn: conn} do
      user = insert(:user, firebase_uid: "firebase-uid-123")
      quiz = insert(:quiz, user: user, title: "Old Title")

      conn =
        conn
        |> authenticate()
        |> put("/api/quizzes/#{quiz.id}", %{quiz: %{title: "New Title"}})

      response = json_response(conn, 200)

      assert response["data"]["title"] == "New Title"
    end

    test "returns 404 for quiz owned by another user", %{conn: conn} do
      insert(:user, firebase_uid: "firebase-uid-123")
      other_user = insert(:user)
      quiz = insert(:quiz, user: other_user)

      conn =
        conn
        |> authenticate()
        |> put("/api/quizzes/#{quiz.id}", %{quiz: %{title: "Hacked"}})

      assert json_response(conn, 404)
    end

    test "returns 422 with invalid params", %{conn: conn} do
      user = insert(:user, firebase_uid: "firebase-uid-123")
      quiz = insert(:quiz, user: user)

      conn =
        conn
        |> authenticate()
        |> put("/api/quizzes/#{quiz.id}", %{quiz: %{title: ""}})

      assert json_response(conn, 422)
    end

    test "adds new questions with nested answers", %{conn: conn} do
      user = insert(:user, firebase_uid: "firebase-uid-123")
      quiz = insert(:quiz, user: user)

      questions = [
        %{
          text: "What is 2+2?",
          position: 0,
          answers: [
            %{text: "4", is_correct: true, position: 0},
            %{text: "5", is_correct: false, position: 1}
          ]
        },
        %{
          text: "What is 3+3?",
          position: 1,
          answers: [
            %{text: "6", is_correct: true, position: 0},
            %{text: "7", is_correct: false, position: 1}
          ]
        }
      ]

      conn =
        conn
        |> authenticate()
        |> put("/api/quizzes/#{quiz.id}", %{quiz: %{questions: questions}})

      response = json_response(conn, 200)

      assert length(response["data"]["questions"]) == 2
      first_q = Enum.find(response["data"]["questions"], &(&1["position"] == 0))
      assert first_q["text"] == "What is 2+2?"
      assert length(first_q["answers"]) == 2
    end

    test "updates existing questions by including their id", %{conn: conn} do
      user = insert(:user, firebase_uid: "firebase-uid-123")
      quiz = insert(:quiz, user: user)
      question = insert(:question, quiz: quiz, text: "Old text")
      insert(:answer, question: question, text: "A", is_correct: true)
      insert(:answer, question: question, text: "B", is_correct: false)

      conn =
        conn
        |> authenticate()
        |> put("/api/quizzes/#{quiz.id}", %{
          quiz: %{
            questions: [
              %{
                id: question.id,
                text: "Updated text",
                position: 0,
                answers: [
                  %{text: "New A", is_correct: true, position: 0},
                  %{text: "New B", is_correct: false, position: 1}
                ]
              }
            ]
          }
        })

      response = json_response(conn, 200)

      assert length(response["data"]["questions"]) == 1
      assert hd(response["data"]["questions"])["text"] == "Updated text"
      assert hd(response["data"]["questions"])["id"] == question.id
    end

    test "adds new questions alongside existing ones", %{conn: conn} do
      user = insert(:user, firebase_uid: "firebase-uid-123")
      quiz = insert(:quiz, user: user)
      existing_q = insert(:question, quiz: quiz, text: "Existing", position: 0)
      insert(:answer, question: existing_q, text: "A", is_correct: true)
      insert(:answer, question: existing_q, text: "B", is_correct: false)

      conn =
        conn
        |> authenticate()
        |> put("/api/quizzes/#{quiz.id}", %{
          quiz: %{
            questions: [
              %{
                id: existing_q.id,
                text: "Existing",
                position: 0,
                answers: [
                  %{text: "A", is_correct: true, position: 0},
                  %{text: "B", is_correct: false, position: 1}
                ]
              },
              %{
                text: "Brand new",
                position: 1,
                answers: [
                  %{text: "X", is_correct: true, position: 0},
                  %{text: "Y", is_correct: false, position: 1}
                ]
              }
            ]
          }
        })

      response = json_response(conn, 200)

      assert length(response["data"]["questions"]) == 2
    end

    test "returns 422 when nested question has invalid answer count", %{conn: conn} do
      user = insert(:user, firebase_uid: "firebase-uid-123")
      quiz = insert(:quiz, user: user)

      conn =
        conn
        |> authenticate()
        |> put("/api/quizzes/#{quiz.id}", %{
          quiz: %{
            questions: [
              %{text: "Bad question", answers: [%{text: "Only one", is_correct: true}]}
            ]
          }
        })

      assert json_response(conn, 422)
    end
  end

  describe "DELETE /api/quizzes/:id" do
    test "returns 401 without authentication", %{conn: conn} do
      quiz = insert(:quiz)

      conn = delete(conn, "/api/quizzes/#{quiz.id}")

      assert json_response(conn, 401)
    end

    test "deletes quiz owned by authenticated user", %{conn: conn} do
      user = insert(:user, firebase_uid: "firebase-uid-123")
      quiz = insert(:quiz, user: user)

      conn =
        conn
        |> authenticate()
        |> delete("/api/quizzes/#{quiz.id}")

      assert response(conn, 204)
    end

    test "returns 404 for quiz owned by another user", %{conn: conn} do
      insert(:user, firebase_uid: "firebase-uid-123")
      other_user = insert(:user)
      quiz = insert(:quiz, user: other_user)

      conn =
        conn
        |> authenticate()
        |> delete("/api/quizzes/#{quiz.id}")

      assert json_response(conn, 404)
    end

    test "returns 404 for non-existent quiz", %{conn: conn} do
      insert(:user, firebase_uid: "firebase-uid-123")

      conn =
        conn
        |> authenticate()
        |> delete("/api/quizzes/#{Ecto.UUID.generate()}")

      assert json_response(conn, 404)
    end
  end
end
