defmodule ErQuiz.Rooms.RoomServerTest do
  use ErQuiz.DataCase, async: true

  alias ErQuiz.Rooms.RoomServer

  setup do
    user = insert(:user)
    quiz = insert(:quiz, user: user)
    question = insert(:question, quiz: quiz, position: 0)
    insert(:answer, question: question, text: "Right", is_correct: true, position: 0)
    insert(:answer, question: question, text: "Wrong", is_correct: false, position: 1)

    question2 = insert(:question, quiz: quiz, position: 1, text: "Q2")
    insert(:answer, question: question2, text: "Right2", is_correct: true, position: 0)
    insert(:answer, question: question2, text: "Wrong2", is_correct: false, position: 1)

    quiz = ErQuiz.Repo.preload(quiz, questions: :answers)

    opts = %{room_id: Ecto.UUID.generate(), quiz: quiz, max_players: 10}
    {:ok, pid} = start_supervised({RoomServer, opts})

    %{room_id: opts.room_id, quiz: quiz, pid: pid}
  end

  describe "join/2" do
    test "player joins as pending", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}

      assert {:ok, state} = RoomServer.join(room_id, player)
      assert Map.has_key?(state.pending, player.id)
      refute Map.has_key?(state.players, player.id)
    end

    test "banned player cannot rejoin", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "BadPlayer"}

      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.ban_player(room_id, player.id)

      assert {:error, :banned} = RoomServer.join(room_id, player)
    end

    test "player name defaults to Anonymous", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate()}

      {:ok, state} = RoomServer.join(room_id, player)
      assert state.pending[player.id].name == "Anonymous"
    end

    test "rejects join when game in progress", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.accept_player(room_id, player.id)
      {:ok, _} = RoomServer.start_game(room_id)

      new_player = %{id: Ecto.UUID.generate(), name: "Late"}
      assert {:error, :game_in_progress} = RoomServer.join(room_id, new_player)
    end
  end

  describe "accept_player/2" do
    test "moves player from pending to accepted", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)

      assert {:ok, state} = RoomServer.accept_player(room_id, player.id)
      refute Map.has_key?(state.pending, player.id)
      assert Map.has_key?(state.players, player.id)
    end

    test "returns error for non-pending player", %{room_id: room_id} do
      assert {:error, :player_not_found} = RoomServer.accept_player(room_id, Ecto.UUID.generate())
    end

    test "rejects when game in progress", %{room_id: room_id} do
      p1 = %{id: Ecto.UUID.generate(), name: "P1"}
      p2 = %{id: Ecto.UUID.generate(), name: "P2"}
      {:ok, _} = RoomServer.join(room_id, p1)
      {:ok, _} = RoomServer.join(room_id, p2)
      {:ok, _} = RoomServer.accept_player(room_id, p1.id)
      {:ok, _} = RoomServer.start_game(room_id)

      assert {:error, :game_in_progress} = RoomServer.accept_player(room_id, p2.id)
    end
  end

  describe "leave/2" do
    test "removes pending player", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)

      assert :ok = RoomServer.leave(room_id, player.id)
      {:ok, state} = RoomServer.get_state(room_id)
      refute Map.has_key?(state.pending, player.id)
    end

    test "removes accepted player", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.accept_player(room_id, player.id)

      assert :ok = RoomServer.leave(room_id, player.id)
      {:ok, state} = RoomServer.get_state(room_id)
      refute Map.has_key?(state.players, player.id)
    end
  end

  describe "ban_player/2" do
    test "bans a pending player", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "BadPlayer"}
      {:ok, _} = RoomServer.join(room_id, player)

      assert {:ok, state} = RoomServer.ban_player(room_id, player.id)
      refute Map.has_key?(state.pending, player.id)
      assert MapSet.member?(state.banned, player.id)
    end

    test "rejects when game in progress", %{room_id: room_id} do
      p1 = %{id: Ecto.UUID.generate(), name: "P1"}
      {:ok, _} = RoomServer.join(room_id, p1)
      {:ok, _} = RoomServer.accept_player(room_id, p1.id)
      {:ok, _} = RoomServer.start_game(room_id)

      assert {:error, :game_in_progress} = RoomServer.ban_player(room_id, p1.id)
    end
  end

  describe "update_max_players/2" do
    test "updates max players", %{room_id: room_id} do
      assert {:ok, state} = RoomServer.update_max_players(room_id, 20)
      assert state.max_players == 20
    end

    test "rejects invalid values", %{room_id: room_id} do
      assert {:error, :invalid_max} = RoomServer.update_max_players(room_id, 1)
      assert {:error, :invalid_max} = RoomServer.update_max_players(room_id, 51)
    end
  end

  describe "start_game/1" do
    test "starts game with accepted players", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.accept_player(room_id, player.id)

      assert {:ok, data} = RoomServer.start_game(room_id)
      assert data.phase == :question
      assert data.current_question_index == 0
      assert data.total_questions == 2
      assert data.question != nil
    end

    test "fails with no accepted players", %{room_id: room_id} do
      assert {:error, :no_players} = RoomServer.start_game(room_id)
    end

    test "fails when already started", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.accept_player(room_id, player.id)
      {:ok, _} = RoomServer.start_game(room_id)

      assert {:error, :game_in_progress} = RoomServer.start_game(room_id)
    end
  end

  describe "submit_answer/3" do
    setup %{room_id: room_id, quiz: quiz} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.accept_player(room_id, player.id)
      {:ok, _} = RoomServer.start_game(room_id)

      question = Enum.find(quiz.questions, &(&1.position == 0))
      correct_answer = Enum.find(question.answers, & &1.is_correct)
      wrong_answer = Enum.find(question.answers, &(!&1.is_correct))

      %{player: player, correct_answer: correct_answer, wrong_answer: wrong_answer}
    end

    test "accepts valid answer", %{room_id: room_id, player: player, correct_answer: answer} do
      assert {:ok, data} = RoomServer.submit_answer(room_id, player.id, answer.id)
      assert data.answer_count == 1
    end

    test "rejects duplicate answer", %{room_id: room_id, player: player, correct_answer: answer} do
      {:ok, _} = RoomServer.submit_answer(room_id, player.id, answer.id)
      assert {:error, :already_answered} = RoomServer.submit_answer(room_id, player.id, answer.id)
    end

    test "rejects invalid answer_id", %{room_id: room_id, player: player} do
      assert {:error, :invalid_answer} =
               RoomServer.submit_answer(room_id, player.id, Ecto.UUID.generate())
    end

    test "rejects non-player", %{room_id: room_id, correct_answer: answer} do
      assert {:error, :not_a_player} =
               RoomServer.submit_answer(room_id, Ecto.UUID.generate(), answer.id)
    end
  end

  describe "reveal_answer/1" do
    test "transitions to reveal and calculates scores", %{room_id: room_id, quiz: quiz} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.accept_player(room_id, player.id)
      {:ok, _} = RoomServer.start_game(room_id)

      question = Enum.find(quiz.questions, &(&1.position == 0))
      correct_answer = Enum.find(question.answers, & &1.is_correct)
      {:ok, _} = RoomServer.submit_answer(room_id, player.id, correct_answer.id)

      assert {:ok, data} = RoomServer.reveal_answer(room_id)
      assert data.phase == :reveal
      assert data.player_answers != nil
      assert Map.has_key?(data, :question)
    end

    test "fails when not in question phase", %{room_id: room_id} do
      assert {:error, :not_in_question_phase} = RoomServer.reveal_answer(room_id)
    end
  end

  describe "show_stats/1" do
    test "transitions to stats with leaderboard", %{room_id: room_id, quiz: quiz} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.accept_player(room_id, player.id)
      {:ok, _} = RoomServer.start_game(room_id)

      question = Enum.find(quiz.questions, &(&1.position == 0))
      correct_answer = Enum.find(question.answers, & &1.is_correct)
      {:ok, _} = RoomServer.submit_answer(room_id, player.id, correct_answer.id)
      {:ok, _} = RoomServer.reveal_answer(room_id)

      assert {:ok, data} = RoomServer.show_stats(room_id)
      assert data.phase == :stats
      assert is_list(data.leaderboard)
      assert is_list(data.answer_distribution)
      assert is_map(data.time_metrics)
    end

    test "fails when not in reveal phase", %{room_id: room_id} do
      assert {:error, :not_in_reveal_phase} = RoomServer.show_stats(room_id)
    end
  end

  describe "next_question/1" do
    test "advances to next question", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.accept_player(room_id, player.id)
      {:ok, _} = RoomServer.start_game(room_id)
      {:ok, _} = RoomServer.reveal_answer(room_id)
      {:ok, _} = RoomServer.show_stats(room_id)

      assert {:ok, data} = RoomServer.next_question(room_id)
      assert data.phase == :question
      assert data.current_question_index == 1
    end

    test "finishes when no more questions", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.accept_player(room_id, player.id)
      {:ok, _} = RoomServer.start_game(room_id)

      # Q1
      {:ok, _} = RoomServer.reveal_answer(room_id)
      {:ok, _} = RoomServer.show_stats(room_id)
      {:ok, _} = RoomServer.next_question(room_id)

      # Q2
      {:ok, _} = RoomServer.reveal_answer(room_id)
      {:ok, _} = RoomServer.show_stats(room_id)

      assert {:ok, data} = RoomServer.next_question(room_id)
      assert data.phase == :finished
      assert is_list(data.leaderboard)
    end

    test "fails when not in stats phase", %{room_id: room_id} do
      assert {:error, :not_in_stats_phase} = RoomServer.next_question(room_id)
    end
  end

  describe "scoring" do
    test "correct answer gets +100, wrong gets -100, no answer gets 0", %{
      room_id: room_id,
      quiz: quiz
    } do
      p1 = %{id: Ecto.UUID.generate(), name: "Correct"}
      p2 = %{id: Ecto.UUID.generate(), name: "Wrong"}
      p3 = %{id: Ecto.UUID.generate(), name: "NoAnswer"}
      {:ok, _} = RoomServer.join(room_id, p1)
      {:ok, _} = RoomServer.join(room_id, p2)
      {:ok, _} = RoomServer.join(room_id, p3)
      {:ok, _} = RoomServer.accept_player(room_id, p1.id)
      {:ok, _} = RoomServer.accept_player(room_id, p2.id)
      {:ok, _} = RoomServer.accept_player(room_id, p3.id)
      {:ok, _} = RoomServer.start_game(room_id)

      question = Enum.find(quiz.questions, &(&1.position == 0))
      correct = Enum.find(question.answers, & &1.is_correct)
      wrong = Enum.find(question.answers, &(!&1.is_correct))

      {:ok, _} = RoomServer.submit_answer(room_id, p1.id, correct.id)
      {:ok, _} = RoomServer.submit_answer(room_id, p2.id, wrong.id)
      {:ok, _} = RoomServer.reveal_answer(room_id)
      {:ok, data} = RoomServer.show_stats(room_id)

      p1_entry = Enum.find(data.leaderboard, &(&1.player_id == p1.id))
      p2_entry = Enum.find(data.leaderboard, &(&1.player_id == p2.id))
      p3_entry = Enum.find(data.leaderboard, &(&1.player_id == p3.id))

      assert p1_entry.score == 100
      assert p2_entry.score == -100
      assert p3_entry.score == 0
    end
  end

  describe "timer" do
    test "answer rejected after timer expires", %{room_id: room_id, quiz: quiz} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.accept_player(room_id, player.id)
      {:ok, _} = RoomServer.start_game(room_id)

      # Simulate timer expiry by sending the message directly
      [{pid, _}] = Registry.lookup(ErQuiz.Rooms.Registry, room_id)
      send(pid, :question_timer_expired)
      # Allow GenServer to process the message
      _ = RoomServer.get_state(room_id)

      question = Enum.find(quiz.questions, &(&1.position == 0))
      correct = Enum.find(question.answers, & &1.is_correct)

      assert {:error, :time_expired} = RoomServer.submit_answer(room_id, player.id, correct.id)
    end

    test "timer is cancelled on reveal", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.accept_player(room_id, player.id)
      {:ok, _} = RoomServer.start_game(room_id)
      {:ok, _} = RoomServer.reveal_answer(room_id)

      # Timer message arriving after reveal should be ignored
      [{pid, _}] = Registry.lookup(ErQuiz.Rooms.Registry, room_id)
      send(pid, :question_timer_expired)
      {:ok, state} = RoomServer.get_state(room_id)
      assert state.game.phase == :reveal
    end

    test "game broadcast includes duration and question_started_at", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.accept_player(room_id, player.id)
      {:ok, data} = RoomServer.start_game(room_id)

      assert data.question_started_at != nil
      assert data.question.duration == 10
      assert is_binary(data.question_started_at)
    end
  end

  describe "get_state/1" do
    test "returns current room state", %{room_id: room_id} do
      assert {:ok, state} = RoomServer.get_state(room_id)
      assert state.room_id == room_id
      assert state.game.phase == :lobby
    end

    test "state does not include quiz struct", %{room_id: room_id} do
      {:ok, state} = RoomServer.get_state(room_id)
      refute Map.has_key?(state, :quiz)
    end
  end

  describe "room_exists?/1" do
    test "returns true for existing room", %{room_id: room_id} do
      assert RoomServer.room_exists?(room_id)
    end

    test "returns false for non-existent room" do
      refute RoomServer.room_exists?(Ecto.UUID.generate())
    end
  end

  describe "stop_game/1" do
    test "resets to lobby from question phase, keeps players", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.accept_player(room_id, player.id)
      {:ok, _} = RoomServer.start_game(room_id)

      assert {:ok, state} = RoomServer.stop_game(room_id)
      assert state.game.phase == :lobby
      assert state.game.scores == %{}
      assert state.game.answers == %{}
      assert state.game.questions == []
      assert Map.has_key?(state.players, player.id)
    end

    test "returns error when already in lobby", %{room_id: room_id} do
      assert {:error, :not_in_game} = RoomServer.stop_game(room_id)
    end

    test "cancels timer so answers are rejected after stop", %{room_id: room_id, quiz: quiz} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.accept_player(room_id, player.id)
      {:ok, _} = RoomServer.start_game(room_id)
      {:ok, _} = RoomServer.stop_game(room_id)

      question = Enum.find(quiz.questions, &(&1.position == 0))
      correct = Enum.find(question.answers, & &1.is_correct)

      assert {:error, :not_in_question_phase} =
               RoomServer.submit_answer(room_id, player.id, correct.id)
    end

    test "can start game again after stop", %{room_id: room_id} do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      {:ok, _} = RoomServer.join(room_id, player)
      {:ok, _} = RoomServer.accept_player(room_id, player.id)
      {:ok, _} = RoomServer.start_game(room_id)
      {:ok, _} = RoomServer.stop_game(room_id)

      assert {:ok, data} = RoomServer.start_game(room_id)
      assert data.phase == :question
      assert data.current_question_index == 0
    end
  end

  describe "room not found" do
    test "join returns error for non-existent room" do
      player = %{id: Ecto.UUID.generate(), name: "Alice"}
      assert {:error, :room_not_found} = RoomServer.join(Ecto.UUID.generate(), player)
    end

    test "get_state returns error for non-existent room" do
      assert {:error, :room_not_found} = RoomServer.get_state(Ecto.UUID.generate())
    end
  end
end
