defmodule ErQuiz.Rooms.RoomServer do
  @moduledoc """
  GenServer managing a single quiz room.

  Each room is an independent process holding its own state:
  pending players, accepted players, banned list, and game flow.

  Players join as pending and must be accepted by the admin.
  Admin controls the quiz game flow: start → question → reveal → stats → next → ... → finished.
  State changes are broadcast via PubSub to `room:{room_id}`.
  """

  use GenServer

  alias ErQuiz.Quizzes.Quiz

  @type player :: %{
          id: String.t(),
          name: String.t(),
          joined_at: DateTime.t()
        }

  @type player_answer :: %{
          answer_id: String.t(),
          correct: boolean(),
          answered_at: DateTime.t()
        }

  @type game_phase :: :lobby | :question | :reveal | :stats | :finished

  @type game_state :: %{
          phase: game_phase(),
          current_question_index: non_neg_integer(),
          question_started_at: DateTime.t() | nil,
          accepting_answers: boolean(),
          timer_ref: reference() | nil,
          answers: %{String.t() => player_answer()},
          scores: %{String.t() => integer()},
          questions: [map()]
        }

  @type state :: %{
          room_id: String.t(),
          quiz_id: String.t(),
          quiz: Quiz.t(),
          pending: %{String.t() => player()},
          players: %{String.t() => player()},
          max_players: pos_integer(),
          banned: MapSet.t(String.t()),
          game: game_state()
        }

  @min_players 2
  @max_players 50

  # --- Client API ---

  @spec start_link(map()) :: GenServer.on_start()
  def start_link(opts) do
    room_id = opts.room_id
    user_id = opts.quiz.user_id
    GenServer.start_link(__MODULE__, opts, name: via(room_id, user_id))
  end

  @spec join(String.t(), map()) ::
          {:ok, state()}
          | {:error, :room_full | :banned | :game_in_progress | :room_not_found}
  def join(room_id, player_info) do
    call(room_id, {:join, player_info})
  end

  @spec leave(String.t(), String.t()) :: :ok | {:error, :room_not_found}
  def leave(room_id, player_id) do
    call(room_id, {:leave, player_id})
  end

  @spec accept_player(String.t(), String.t()) ::
          {:ok, state()}
          | {:error, :player_not_found | :room_full | :game_in_progress | :room_not_found}
  def accept_player(room_id, player_id) do
    call(room_id, {:accept_player, player_id})
  end

  @spec ban_player(String.t(), String.t()) ::
          {:ok, state()} | {:error, :player_not_found | :game_in_progress | :room_not_found}
  def ban_player(room_id, player_id) do
    call(room_id, {:ban_player, player_id})
  end

  @spec update_max_players(String.t(), pos_integer()) ::
          {:ok, state()} | {:error, :invalid_max | :room_not_found}
  def update_max_players(room_id, max) do
    call(room_id, {:update_max_players, max})
  end

  @spec remove_player(String.t(), String.t()) ::
          {:ok, state()} | {:error, :player_not_found | :game_in_progress | :room_not_found}
  def remove_player(room_id, player_id) do
    call(room_id, {:remove_player, player_id})
  end

  @spec get_state(String.t()) :: {:ok, state()} | {:error, :room_not_found}
  def get_state(room_id) do
    call(room_id, :get_state)
  end

  @spec start_game(String.t()) ::
          {:ok, map()}
          | {:error, :no_players | :no_questions | :game_in_progress | :room_not_found}
  def start_game(room_id) do
    call(room_id, :start_game)
  end

  @spec submit_answer(String.t(), String.t(), String.t()) ::
          {:ok, map()}
          | {:error,
             :not_in_question_phase
             | :not_a_player
             | :already_answered
             | :invalid_answer
             | :time_expired
             | :room_not_found}
  def submit_answer(room_id, player_id, answer_id) do
    call(room_id, {:submit_answer, player_id, answer_id})
  end

  @spec reveal_answer(String.t()) ::
          {:ok, map()} | {:error, :not_in_question_phase | :room_not_found}
  def reveal_answer(room_id) do
    call(room_id, :reveal_answer)
  end

  @spec show_stats(String.t()) ::
          {:ok, map()} | {:error, :not_in_reveal_phase | :room_not_found}
  def show_stats(room_id) do
    call(room_id, :show_stats)
  end

  @spec next_question(String.t()) ::
          {:ok, map()} | {:error, :not_in_stats_phase | :room_not_found}
  def next_question(room_id) do
    call(room_id, :next_question)
  end

  @spec stop_game(String.t()) ::
          {:ok, state()} | {:error, :not_in_game | :room_not_found}
  def stop_game(room_id) do
    call(room_id, :stop_game)
  end

  @spec room_exists?(String.t()) :: boolean()
  def room_exists?(room_id) do
    case Registry.lookup(ErQuiz.Rooms.Registry, room_id) do
      [{_pid, _}] -> true
      [] -> false
    end
  end

  @spec find_room_for_user(String.t()) :: {:ok, String.t()} | :none
  def find_room_for_user(user_id) do
    case Registry.select(ErQuiz.Rooms.Registry, [{{:"$1", :_, user_id}, [], [:"$1"]}]) do
      [room_id | _] -> {:ok, room_id}
      [] -> :none
    end
  end

  # --- Server Callbacks ---

  @impl true
  def init(opts) do
    state = %{
      room_id: opts.room_id,
      quiz_id: opts.quiz.id,
      quiz: opts.quiz,
      pending: %{},
      players: %{},
      max_players: opts.max_players,
      banned: MapSet.new(),
      game: %{
        phase: :lobby,
        current_question_index: 0,
        question_started_at: nil,
        accepting_answers: false,
        timer_ref: nil,
        answers: %{},
        scores: %{},
        questions: []
      }
    }

    {:ok, state}
  end

  @impl true
  # --- Lobby-only operations (guarded) ---

  def handle_call({:join, player_info}, _from, %{game: %{phase: phase}} = state)
      when phase != :lobby do
    player_id = player_info.id

    if MapSet.member?(state.banned, player_id) do
      {:reply, {:error, :banned}, state}
    else
      {:reply, {:error, :game_in_progress}, state}
    end
  end

  def handle_call({:join, player_info}, _from, state) do
    player_id = player_info.id

    cond do
      MapSet.member?(state.banned, player_id) ->
        {:reply, {:error, :banned}, state}

      Map.has_key?(state.pending, player_id) or Map.has_key?(state.players, player_id) ->
        {:reply, {:ok, sanitize_state(state)}, state}

      true ->
        player = %{
          id: player_id,
          name: player_info[:name] || "Anonymous",
          joined_at: DateTime.utc_now()
        }

        new_state = %{state | pending: Map.put(state.pending, player_id, player)}

        :telemetry.execute([:er_quiz, :rooms, :join], %{count: 1}, %{room_id: state.room_id})
        broadcast(new_state)
        {:reply, {:ok, sanitize_state(new_state)}, new_state}
    end
  end

  def handle_call({:accept_player, _player_id}, _from, %{game: %{phase: phase}} = state)
      when phase != :lobby do
    {:reply, {:error, :game_in_progress}, state}
  end

  def handle_call({:accept_player, player_id}, _from, state) do
    case Map.pop(state.pending, player_id) do
      {nil, _} ->
        {:reply, {:error, :player_not_found}, state}

      {player, new_pending} ->
        if map_size(state.players) >= state.max_players do
          {:reply, {:error, :room_full}, state}
        else
          new_state = %{
            state
            | pending: new_pending,
              players: Map.put(state.players, player_id, player)
          }

          broadcast_accept(new_state, player_id)
          broadcast(new_state)
          {:reply, {:ok, sanitize_state(new_state)}, new_state}
        end
    end
  end

  def handle_call({:leave, player_id}, _from, state) do
    new_state = %{
      state
      | pending: Map.delete(state.pending, player_id),
        players: Map.delete(state.players, player_id)
    }

    :telemetry.execute([:er_quiz, :rooms, :leave], %{count: 1}, %{room_id: state.room_id})
    broadcast(new_state)
    {:reply, :ok, new_state}
  end

  def handle_call({:ban_player, _player_id}, _from, %{game: %{phase: phase}} = state)
      when phase != :lobby do
    {:reply, {:error, :game_in_progress}, state}
  end

  def handle_call({:ban_player, player_id}, _from, state) do
    if Map.has_key?(state.pending, player_id) or Map.has_key?(state.players, player_id) do
      new_state = %{
        state
        | pending: Map.delete(state.pending, player_id),
          players: Map.delete(state.players, player_id),
          banned: MapSet.put(state.banned, player_id)
      }

      broadcast_ban(new_state, player_id)
      broadcast(new_state)
      {:reply, {:ok, sanitize_state(new_state)}, new_state}
    else
      {:reply, {:error, :player_not_found}, state}
    end
  end

  def handle_call({:update_max_players, max}, _from, state) do
    if max < @min_players or max > @max_players do
      {:reply, {:error, :invalid_max}, state}
    else
      new_state = %{state | max_players: max}
      broadcast(new_state)
      {:reply, {:ok, sanitize_state(new_state)}, new_state}
    end
  end

  def handle_call({:remove_player, _player_id}, _from, %{game: %{phase: phase}} = state)
      when phase != :lobby do
    {:reply, {:error, :game_in_progress}, state}
  end

  def handle_call({:remove_player, player_id}, _from, state) do
    if Map.has_key?(state.pending, player_id) or Map.has_key?(state.players, player_id) do
      new_state = %{
        state
        | pending: Map.delete(state.pending, player_id),
          players: Map.delete(state.players, player_id),
          banned: MapSet.put(state.banned, player_id)
      }

      broadcast_ban(new_state, player_id)
      broadcast(new_state)
      {:reply, {:ok, sanitize_state(new_state)}, new_state}
    else
      {:reply, {:error, :player_not_found}, state}
    end
  end

  def handle_call(:get_state, _from, state) do
    {:reply, {:ok, sanitize_state(state)}, state}
  end

  # --- Game flow operations ---

  def handle_call(:start_game, _from, %{game: %{phase: :lobby}} = state) do
    questions = sort_questions(state.quiz.questions)

    cond do
      map_size(state.players) == 0 ->
        {:reply, {:error, :no_players}, state}

      questions == [] ->
        {:reply, {:error, :no_questions}, state}

      true ->
        scores = state.players |> Map.keys() |> Map.new(&{&1, 0})
        first_question = List.first(questions)
        duration = first_question.duration
        timer_ref = Process.send_after(self(), :question_timer_expired, duration * 1000)

        game = %{
          state.game
          | phase: :question,
            current_question_index: 0,
            question_started_at: DateTime.utc_now(),
            accepting_answers: true,
            timer_ref: timer_ref,
            answers: %{},
            scores: scores,
            questions: questions
        }

        new_state = %{state | game: game}
        broadcast_game_state(new_state)
        {:reply, {:ok, build_game_broadcast(new_state)}, new_state}
    end
  end

  def handle_call(:start_game, _from, state) do
    {:reply, {:error, :game_in_progress}, state}
  end

  def handle_call(
        {:submit_answer, player_id, answer_id},
        _from,
        %{game: %{phase: :question}} = state
      ) do
    question = current_question(state)
    valid_answer_ids = Enum.map(question.answers, & &1.id)

    cond do
      not state.game.accepting_answers ->
        {:reply, {:error, :time_expired}, state}

      not Map.has_key?(state.players, player_id) ->
        {:reply, {:error, :not_a_player}, state}

      Map.has_key?(state.game.answers, player_id) ->
        {:reply, {:error, :already_answered}, state}

      answer_id not in valid_answer_ids ->
        {:reply, {:error, :invalid_answer}, state}

      true ->
        correct = Enum.any?(question.answers, &(&1.id == answer_id and &1.is_correct))

        answer = %{
          answer_id: answer_id,
          correct: correct,
          answered_at: DateTime.utc_now()
        }

        new_answers = Map.put(state.game.answers, player_id, answer)
        new_game = %{state.game | answers: new_answers}
        new_state = %{state | game: new_game}

        broadcast_answer_count(new_state)
        broadcast_answer_acknowledged(new_state, player_id)
        {:reply, {:ok, build_game_broadcast(new_state)}, new_state}
    end
  end

  def handle_call({:submit_answer, _player_id, _answer_id}, _from, state) do
    {:reply, {:error, :not_in_question_phase}, state}
  end

  def handle_call(:reveal_answer, _from, %{game: %{phase: :question}} = state) do
    cancel_timer(state.game.timer_ref)
    new_scores = calculate_round_scores(state)

    new_game = %{
      state.game
      | phase: :reveal,
        accepting_answers: false,
        timer_ref: nil,
        scores: merge_scores(state.game.scores, new_scores)
    }

    new_state = %{state | game: new_game}
    broadcast_game_state(new_state)
    {:reply, {:ok, build_game_broadcast(new_state)}, new_state}
  end

  def handle_call(:reveal_answer, _from, state) do
    {:reply, {:error, :not_in_question_phase}, state}
  end

  def handle_call(:show_stats, _from, %{game: %{phase: :reveal}} = state) do
    new_game = %{state.game | phase: :stats}
    new_state = %{state | game: new_game}
    broadcast_game_state(new_state)
    {:reply, {:ok, build_game_broadcast(new_state)}, new_state}
  end

  def handle_call(:show_stats, _from, state) do
    {:reply, {:error, :not_in_reveal_phase}, state}
  end

  def handle_call(:next_question, _from, %{game: %{phase: :stats}} = state) do
    next_index = state.game.current_question_index + 1

    if next_index >= length(state.game.questions) do
      new_game = %{state.game | phase: :finished}
      new_state = %{state | game: new_game}
      broadcast_game_state(new_state)
      {:reply, {:ok, build_game_broadcast(new_state)}, new_state}
    else
      next_question = Enum.at(state.game.questions, next_index)
      duration = next_question.duration
      timer_ref = Process.send_after(self(), :question_timer_expired, duration * 1000)

      new_game = %{
        state.game
        | phase: :question,
          current_question_index: next_index,
          question_started_at: DateTime.utc_now(),
          accepting_answers: true,
          timer_ref: timer_ref,
          answers: %{}
      }

      new_state = %{state | game: new_game}
      broadcast_game_state(new_state)
      {:reply, {:ok, build_game_broadcast(new_state)}, new_state}
    end
  end

  def handle_call(:next_question, _from, state) do
    {:reply, {:error, :not_in_stats_phase}, state}
  end

  def handle_call(:stop_game, _from, %{game: %{phase: :lobby}} = state) do
    {:reply, {:error, :not_in_game}, state}
  end

  def handle_call(:stop_game, _from, state) do
    cancel_timer(state.game.timer_ref)

    game = %{
      state.game
      | phase: :lobby,
        current_question_index: 0,
        question_started_at: nil,
        accepting_answers: false,
        timer_ref: nil,
        answers: %{},
        scores: %{},
        questions: []
    }

    new_state = %{state | game: game}
    broadcast_game_stopped(new_state)
    broadcast(new_state)
    {:reply, {:ok, sanitize_state(new_state)}, new_state}
  end

  @impl true
  @spec handle_info(term(), state()) :: {:noreply, state()}
  def handle_info(:question_timer_expired, %{game: %{phase: :question}} = state) do
    new_game = %{state.game | accepting_answers: false, timer_ref: nil}
    new_state = %{state | game: new_game}
    broadcast_timer_expired(new_state)
    {:noreply, new_state}
  end

  def handle_info(:question_timer_expired, state) do
    # Timer fired after phase already changed; ignore
    {:noreply, state}
  end

  # --- Private ---

  defp via(room_id, user_id) do
    {:via, Registry, {ErQuiz.Rooms.Registry, room_id, user_id}}
  end

  defp call(room_id, message) do
    case Registry.lookup(ErQuiz.Rooms.Registry, room_id) do
      [{pid, _}] -> GenServer.call(pid, message)
      [] -> {:error, :room_not_found}
    end
  end

  defp cancel_timer(nil), do: :ok

  defp cancel_timer(ref) do
    Process.cancel_timer(ref)
    :ok
  end

  defp sanitize_state(state) do
    Map.drop(state, [:quiz])
  end

  defp current_question(%{game: %{questions: questions, current_question_index: idx}}) do
    Enum.at(questions, idx)
  end

  defp sort_questions(questions) do
    questions
    |> Enum.sort_by(& &1.position)
  end

  defp calculate_round_scores(state) do
    state.game.answers
    |> Enum.map(fn {player_id, answer} ->
      score = if answer.correct, do: 100, else: -100
      {player_id, score}
    end)
    |> Map.new()
  end

  defp merge_scores(cumulative, round_scores) do
    Map.merge(cumulative, round_scores, fn _k, old, new -> old + new end)
  end

  @spec build_game_broadcast(state()) :: map()
  defp build_game_broadcast(state) do
    game = state.game
    phase = game.phase
    question = if game.questions != [], do: current_question(state), else: nil

    base = %{
      phase: phase,
      current_question_index: game.current_question_index,
      total_questions: length(game.questions),
      total_players: map_size(state.players),
      answer_count: map_size(game.answers),
      question_started_at:
        game.question_started_at && DateTime.to_iso8601(game.question_started_at),
      accepting_answers: game.accepting_answers
    }

    base
    |> maybe_add_question(question, phase)
    |> maybe_add_reveal_data(state, phase)
    |> maybe_add_stats(state, phase)
    |> maybe_add_leaderboard(state, phase)
  end

  defp maybe_add_question(payload, nil, _phase), do: payload

  defp maybe_add_question(payload, question, phase) when phase in [:question, :reveal, :stats] do
    sanitized_answers =
      question.answers
      |> Enum.sort_by(& &1.position)
      |> Enum.map(fn a ->
        answer = %{id: a.id, text: a.text, position: a.position}

        if phase in [:reveal, :stats] do
          Map.put(answer, :is_correct, a.is_correct)
        else
          answer
        end
      end)

    Map.put(payload, :question, %{
      id: question.id,
      text: question.text,
      duration: question.duration,
      answers: sanitized_answers
    })
  end

  defp maybe_add_question(payload, _question, _phase), do: payload

  defp maybe_add_reveal_data(payload, state, phase) when phase in [:reveal, :stats] do
    player_answers =
      state.game.answers
      |> Enum.map(fn {pid, a} ->
        name = get_in(state.players, [pid, :name]) || "Unknown"
        {pid, %{answer_id: a.answer_id, correct: a.correct, name: name}}
      end)
      |> Map.new()

    Map.put(payload, :player_answers, player_answers)
  end

  defp maybe_add_reveal_data(payload, _state, _phase), do: payload

  defp maybe_add_stats(payload, state, phase) when phase in [:stats, :finished] do
    question = current_question(state)
    answers = state.game.answers

    distribution =
      if question do
        question.answers
        |> Enum.map(fn a ->
          count = Enum.count(answers, fn {_pid, pa} -> pa.answer_id == a.id end)
          %{answer_id: a.id, text: a.text, count: count, is_correct: a.is_correct}
        end)
      else
        []
      end

    time_metrics =
      if state.game.question_started_at do
        times =
          answers
          |> Enum.map(fn {_pid, a} ->
            DateTime.diff(a.answered_at, state.game.question_started_at, :millisecond) / 1000
          end)
          |> Enum.sort()

        if times != [] do
          %{
            fastest: List.first(times),
            slowest: List.last(times),
            average: Float.round(Enum.sum(times) / length(times), 1)
          }
        else
          %{fastest: 0, slowest: 0, average: 0}
        end
      else
        %{fastest: 0, slowest: 0, average: 0}
      end

    payload
    |> Map.put(:answer_distribution, distribution)
    |> Map.put(:time_metrics, time_metrics)
  end

  defp maybe_add_stats(payload, _state, _phase), do: payload

  defp maybe_add_leaderboard(payload, state, phase) when phase in [:stats, :finished] do
    leaderboard =
      state.game.scores
      |> Enum.map(fn {pid, score} ->
        name = get_in(state.players, [pid, :name]) || "Unknown"
        %{player_id: pid, name: name, score: score}
      end)
      |> Enum.sort_by(& &1.score, :desc)

    Map.put(payload, :leaderboard, leaderboard)
  end

  defp maybe_add_leaderboard(payload, _state, _phase), do: payload

  # --- Broadcasting ---

  defp broadcast(state) do
    Phoenix.PubSub.broadcast(
      ErQuiz.PubSub,
      "room:#{state.room_id}",
      {:room_state_updated, sanitize_state(state)}
    )
  end

  defp broadcast_accept(state, player_id) do
    Phoenix.PubSub.broadcast(
      ErQuiz.PubSub,
      "room:#{state.room_id}",
      {:player_accepted, player_id}
    )
  end

  defp broadcast_ban(state, player_id) do
    Phoenix.PubSub.broadcast(
      ErQuiz.PubSub,
      "room:#{state.room_id}",
      {:player_banned, player_id}
    )
  end

  defp broadcast_game_state(state) do
    Phoenix.PubSub.broadcast(
      ErQuiz.PubSub,
      "room:#{state.room_id}",
      {:game_state_updated, build_game_broadcast(state)}
    )
  end

  defp broadcast_timer_expired(state) do
    Phoenix.PubSub.broadcast(
      ErQuiz.PubSub,
      "room:#{state.room_id}",
      {:timer_expired, %{}}
    )
  end

  defp broadcast_answer_count(state) do
    Phoenix.PubSub.broadcast(
      ErQuiz.PubSub,
      "room:#{state.room_id}",
      {:answer_count_updated, map_size(state.game.answers)}
    )
  end

  defp broadcast_game_stopped(state) do
    Phoenix.PubSub.broadcast(
      ErQuiz.PubSub,
      "room:#{state.room_id}",
      {:game_stopped, %{}}
    )
  end

  defp broadcast_answer_acknowledged(state, player_id) do
    Phoenix.PubSub.broadcast(
      ErQuiz.PubSub,
      "room:#{state.room_id}",
      {:answer_acknowledged, player_id}
    )
  end
end
