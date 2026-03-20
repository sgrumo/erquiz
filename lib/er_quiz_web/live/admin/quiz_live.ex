defmodule ErQuizWeb.Admin.QuizLive do
  @moduledoc "Admin LiveView for quiz detail, questions, and room management."

  use ErQuizWeb, :live_view

  alias ErQuiz.{Quizzes, Rooms}
  alias ErQuiz.Quizzes.{Question, Quiz}

  @impl true
  @spec mount(map(), map(), Phoenix.LiveView.Socket.t()) :: {:ok, Phoenix.LiveView.Socket.t()}
  def mount(%{"id" => id}, _session, socket) do
    case Quizzes.get_quiz_for_user(id, socket.assigns.current_user.id) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "Quiz not found")
         |> push_navigate(to: ~p"/admin")}

      quiz ->
        active_room = Rooms.find_active_room(socket.assigns.current_user.id)

        {:ok,
         socket
         |> assign(
           quiz: quiz,
           page_title: quiz.title,
           max_players_input: "10",
           active_room: active_room
         )
         |> assign_quiz_form(quiz)
         |> reset_question_form()}
    end
  end

  @impl true
  @spec handle_params(map(), String.t(), Phoenix.LiveView.Socket.t()) ::
          {:noreply, Phoenix.LiveView.Socket.t()}
  def handle_params(_params, _uri, socket) do
    {:noreply, socket}
  end

  @impl true
  @spec handle_event(String.t(), map(), Phoenix.LiveView.Socket.t()) ::
          {:noreply, Phoenix.LiveView.Socket.t()}

  # --- Quiz events ---

  def handle_event("validate_quiz", %{"quiz" => params}, socket) do
    form =
      socket.assigns.quiz
      |> Quiz.changeset(params)
      |> Map.put(:action, :validate)
      |> to_form()

    {:noreply, assign(socket, quiz_form: form)}
  end

  def handle_event("save_quiz", %{"quiz" => params}, socket) do
    case Quizzes.update_quiz(socket.assigns.quiz, params) do
      {:ok, quiz} ->
        {:noreply,
         socket
         |> assign(quiz: quiz, page_title: quiz.title)
         |> assign_quiz_form(quiz)
         |> put_flash(:info, "Quiz saved")}

      {:error, :unprocessable_entity, _errors} ->
        form =
          socket.assigns.quiz
          |> Quiz.changeset(params)
          |> Map.put(:action, :validate)
          |> to_form()

        {:noreply, assign(socket, quiz_form: form)}
    end
  end

  # --- Room events ---

  def handle_event("start_quiz", %{"max_players" => max_str}, socket) do
    max = parse_int(max_str, 10)

    case Rooms.open_room(socket.assigns.quiz, max) do
      {:ok, room_id} ->
        display_url = ~p"/rooms/#{room_id}"

        {:noreply,
         socket
         |> put_flash(:info, "Room opened")
         |> push_event("open_room_tab", %{url: display_url})
         |> push_navigate(to: ~p"/admin/rooms/#{room_id}")}

      {:error, :invalid_max} ->
        {:noreply, put_flash(socket, :error, "Max players must be between 2 and 50")}

      {:error, :room_already_active} ->
        {:noreply, put_flash(socket, :error, "You already have an active quiz room")}
    end
  end

  def handle_event("update_max_players_input", %{"max_players" => val}, socket) do
    {:noreply, assign(socket, max_players_input: val)}
  end

  # --- Question events ---

  def handle_event("validate_question", %{"question" => params}, socket) do
    answer_params = params["answers"] || socket.assigns.answer_params
    normalized = normalize_answers(answer_params)

    form =
      %Question{}
      |> Question.changeset(Map.put(params, "answers", normalized))
      |> Map.put(:action, :validate)
      |> to_form()

    {:noreply, assign(socket, question_form: form, answer_params: answer_params)}
  end

  def handle_event("save_question", %{"question" => params}, socket) do
    answer_params = params["answers"] || socket.assigns.answer_params
    normalized = normalize_answers(answer_params)
    attrs = Map.put(params, "answers", normalized)

    case socket.assigns.editing_question_id do
      nil -> create_question(socket, attrs, answer_params)
      id -> update_question(socket, id, attrs, answer_params)
    end
  end

  def handle_event("edit_question", %{"id" => question_id}, socket) do
    question = Enum.find(socket.assigns.quiz.questions, &(&1.id == question_id))

    if question do
      answer_params = answers_to_params(question.answers)

      form =
        question
        |> Question.changeset(%{})
        |> to_form()

      {:noreply,
       assign(socket,
         editing_question_id: question_id,
         question_form: form,
         answer_params: answer_params,
         answer_count: length(question.answers),
         form_errors: %{}
       )}
    else
      {:noreply, socket}
    end
  end

  def handle_event("cancel_edit", _params, socket) do
    {:noreply, reset_question_form(socket)}
  end

  def handle_event("add_answer", _params, socket) do
    count = socket.assigns.answer_count

    if count < 6 do
      new_params =
        Map.put(socket.assigns.answer_params, to_string(count), %{
          "text" => "",
          "is_correct" => "false",
          "position" => to_string(count)
        })

      {:noreply, assign(socket, answer_count: count + 1, answer_params: new_params)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("remove_answer", %{"index" => index}, socket) do
    count = socket.assigns.answer_count
    idx = String.to_integer(index)

    if count > 2 do
      new_params =
        socket.assigns.answer_params
        |> Enum.reject(fn {k, _v} -> String.to_integer(k) == idx end)
        |> Enum.sort_by(fn {k, _v} -> String.to_integer(k) end)
        |> Enum.with_index()
        |> Enum.map(fn {{_old_k, v}, new_k} ->
          {to_string(new_k), Map.put(v, "position", to_string(new_k))}
        end)
        |> Map.new()

      {:noreply, assign(socket, answer_count: count - 1, answer_params: new_params)}
    else
      {:noreply, socket}
    end
  end

  # --- Render ---

  @impl true
  @spec render(map()) :: Phoenix.LiveView.Rendered.t()
  def render(assigns) do
    ~H"""
    <nav>
      <span class="nav-brand">ErQuiz Admin</span>
      <a href={~p"/admin"}>Dashboard</a>
      <span class="nav-user">{@current_user.email}</span>
      <form action={~p"/admin/session"} method="post" style="margin:0;">
        <input type="hidden" name="_method" value="delete" />
        <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
        <button type="submit" class="btn btn-secondary" style="padding:0.25rem 0.75rem;font-size:0.8rem;">
          Sign out
        </button>
      </form>
    </nav>
    <div class="container">
      <h1>{@quiz.title}</h1>

      <div style="display:flex;gap:0;margin-bottom:2rem;border-bottom:2px solid #ddd;">
        <.tab_link label="Overview" to={~p"/admin/quizzes/#{@quiz.id}"} active={@live_action == :detail} />
        <.tab_link
          label={"Questions (#{length(@quiz.questions)})"}
          to={~p"/admin/quizzes/#{@quiz.id}/questions"}
          active={@live_action == :questions}
        />
      </div>

      <%= if @live_action == :detail do %>
        <.detail_tab {assigns} />
      <% else %>
        <.questions_tab {assigns} />
      <% end %>
    </div>
    """
  end

  @spec tab_link(map()) :: Phoenix.LiveView.Rendered.t()
  defp tab_link(assigns) do
    ~H"""
    <a
      href={@to}
      style={"padding:0.6rem 1.2rem;text-decoration:none;font-weight:600;border-bottom:2px solid #{if @active, do: "#4285f4", else: "transparent"};margin-bottom:-2px;color:#{if @active, do: "#4285f4", else: "#666"};"}
    >
      {@label}
    </a>
    """
  end

  @spec detail_tab(map()) :: Phoenix.LiveView.Rendered.t()
  defp detail_tab(assigns) do
    ~H"""
    <div style="background:#fff;padding:1.5rem;border-radius:8px;border:1px solid #ddd;margin-bottom:2rem;">
      <h2 style="margin-top:0;margin-bottom:1rem;">Quiz Details</h2>
      <.form for={@quiz_form} phx-change="validate_quiz" phx-submit="save_quiz">
        <div style="margin-bottom:0.75rem;">
          <label for="quiz_title" style="display:block;font-weight:600;margin-bottom:0.25rem;">Title</label>
          <input
            type="text"
            id="quiz_title"
            name="quiz[title]"
            value={@quiz_form[:title].value}
            style="width:100%;padding:0.5rem;border:1px solid #ccc;border-radius:4px;font-size:1.1rem;"
            phx-debounce="300"
          />
          <span :for={{msg, _} <- @quiz_form[:title].errors} style="color:red;font-size:0.85rem;">
            {msg}
          </span>
        </div>
        <div style="margin-bottom:0.75rem;">
          <label for="quiz_description" style="display:block;font-weight:600;margin-bottom:0.25rem;">Description</label>
          <textarea
            id="quiz_description"
            name="quiz[description]"
            rows="2"
            style="width:100%;padding:0.5rem;border:1px solid #ccc;border-radius:4px;"
            phx-debounce="300"
          >{@quiz_form[:description].value}</textarea>
        </div>
        <button type="submit" class="btn btn-primary" style="padding:0.4rem 1rem;">Save Quiz</button>
      </.form>
    </div>

    <%= case @active_room do %>
      <% {:ok, active_room_id} -> %>
        <div style="background:#fff8e1;padding:1.5rem;border-radius:8px;border:1px solid #ffe082;">
          <h2 style="margin-top:0;margin-bottom:0.75rem;">Active Room</h2>
          <p style="color:#666;margin-top:0;">You already have an active quiz room.</p>
          <a href={~p"/admin/rooms/#{active_room_id}"} class="btn btn-primary" style="padding:0.5rem 1.5rem;font-weight:600;text-decoration:none;">
            Go to Room
          </a>
        </div>
      <% :none -> %>
        <div style="background:#f0fff0;padding:1.5rem;border-radius:8px;border:1px solid #c0e0c0;">
          <h2 style="margin-top:0;margin-bottom:0.75rem;">Start Quiz</h2>
          <p :if={@quiz.questions == []} style="color:#999;">
            Add at least one question before starting.
            <a href={~p"/admin/quizzes/#{@quiz.id}/questions"} style="color:#4285f4;">Go to Questions</a>
          </p>
          <form :if={@quiz.questions != []} id="start-quiz-form" phx-submit="start_quiz" phx-change="update_max_players_input" phx-hook="OpenRoomTab">
            <p style="color:#666;margin-top:0;">
              {length(@quiz.questions)} question(s) ready. Set the maximum number of players and start.
            </p>
            <div style="display:flex;align-items:center;gap:1rem;">
              <label style="font-weight:600;white-space:nowrap;">Max players</label>
              <input
                type="number"
                name="max_players"
                value={@max_players_input}
                min="2"
                max="50"
                style="width:80px;padding:0.5rem;border:1px solid #ccc;border-radius:4px;"
              />
              <button type="submit" class="btn btn-primary" style="padding:0.5rem 1.5rem;font-weight:600;">
                Start
              </button>
            </div>
          </form>
        </div>
    <% end %>
    """
  end

  @spec questions_tab(map()) :: Phoenix.LiveView.Rendered.t()
  defp questions_tab(assigns) do
    ~H"""
    <div>
      <%= if @quiz.questions == [] do %>
        <p style="color:#666;">No questions yet. Add one below.</p>
      <% else %>
        <%= for {question, qi} <- Enum.with_index(@quiz.questions) do %>
          <div style={"background:#{if @editing_question_id == question.id, do: "#e8f0fe", else: "#f9f9f9"};padding:1rem;border-radius:8px;margin-bottom:1rem;border:1px solid #{if @editing_question_id == question.id, do: "#4285f4", else: "#ddd"};"}>
            <div style="display:flex;justify-content:space-between;align-items:flex-start;">
              <div>
                <strong>Q{qi + 1}.</strong> {question.text}
                <span style="color:#888;font-size:0.85rem;margin-left:0.5rem;">({question.duration}s)</span>
              </div>
              <button
                :if={@editing_question_id != question.id}
                type="button"
                phx-click="edit_question"
                phx-value-id={question.id}
                style="padding:0.2rem 0.5rem;font-size:0.8rem;cursor:pointer;border:1px solid #ccc;border-radius:4px;background:#fff;"
              >
                Edit
              </button>
              <span
                :if={@editing_question_id == question.id}
                style="font-size:0.8rem;color:#4285f4;font-weight:600;"
              >
                Editing
              </span>
            </div>
            <ul style="margin:0.5rem 0 0 1rem;padding:0;">
              <%= for answer <- question.answers do %>
                <li style={"margin:0.25rem 0;#{if answer.is_correct, do: "color:green;font-weight:600;", else: ""}"}>
                  {answer.text}
                  <span :if={answer.is_correct}> ✓</span>
                </li>
              <% end %>
            </ul>
          </div>
        <% end %>
      <% end %>
    </div>

    <div style="margin-top:2rem;background:#f0f7ff;padding:1.5rem;border-radius:8px;border:1px solid #cce0ff;">
      <h3 style="margin-top:0;margin-bottom:0.75rem;">
        {if @editing_question_id, do: "Edit Question", else: "Add Question"}
      </h3>

      <span :if={@form_errors[:answers]} style="color:red;font-size:0.85rem;display:block;margin-bottom:0.75rem;">
        {format_error(@form_errors[:answers])}
      </span>

      <.form for={@question_form} phx-change="validate_question" phx-submit="save_question">
        <div style="margin-bottom:0.75rem;">
          <label for="question_text" style="display:block;font-weight:600;margin-bottom:0.25rem;">Question text</label>
          <input
            type="text"
            id="question_text"
            name="question[text]"
            value={@question_form[:text].value}
            style="width:100%;padding:0.5rem;border:1px solid #ccc;border-radius:4px;"
            phx-debounce="300"
          />
          <span :for={{msg, _} <- @question_form[:text].errors} style="color:red;font-size:0.85rem;">
            {msg}
          </span>
        </div>

        <div style="margin-bottom:0.75rem;">
          <label for="question_duration" style="display:block;font-weight:600;margin-bottom:0.25rem;">Duration (seconds)</label>
          <input
            type="number"
            id="question_duration"
            name="question[duration]"
            value={@question_form[:duration].value}
            min="1"
            max="300"
            style="width:100px;padding:0.5rem;border:1px solid #ccc;border-radius:4px;"
          />
          <span :for={{msg, _} <- @question_form[:duration].errors} style="color:red;font-size:0.85rem;">
            {msg}
          </span>
        </div>

        <div style="margin-bottom:0.75rem;">
          <label style="display:block;font-weight:600;margin-bottom:0.5rem;">Answers</label>
          <%= for i <- 0..(@answer_count - 1) do %>
            <div style="display:flex;align-items:center;gap:0.5rem;margin-bottom:0.5rem;">
              <input
                type="text"
                name={"question[answers][#{i}][text]"}
                value={get_in(@answer_params, [to_string(i), "text"]) || ""}
                placeholder={"Answer #{i + 1}"}
                style="flex:1;padding:0.5rem;border:1px solid #ccc;border-radius:4px;"
                phx-debounce="300"
              />
              <input type="hidden" name={"question[answers][#{i}][position]"} value={i} />
              <input type="hidden" name={"question[answers][#{i}][is_correct]"} value="false" />
              <label style="display:flex;align-items:center;gap:0.25rem;white-space:nowrap;">
                <input
                  type="checkbox"
                  name={"question[answers][#{i}][is_correct]"}
                  value="true"
                  checked={get_in(@answer_params, [to_string(i), "is_correct"]) == "true"}
                /> Correct
              </label>
              <button
                :if={@answer_count > 2}
                type="button"
                phx-click="remove_answer"
                phx-value-index={i}
                style="color:red;border:none;background:none;cursor:pointer;font-size:1.2rem;"
              >
                ×
              </button>
            </div>
          <% end %>
          <button
            :if={@answer_count < 6}
            type="button"
            phx-click="add_answer"
            style="padding:0.25rem 0.75rem;font-size:0.85rem;cursor:pointer;"
          >
            + Add Answer
          </button>
        </div>

        <div style="display:flex;gap:0.5rem;">
          <button
            :if={@editing_question_id}
            type="button"
            phx-click="cancel_edit"
            class="btn btn-secondary"
            style="padding:0.4rem 1rem;"
          >
            Cancel edit
          </button>
          <button type="submit" class="btn btn-primary" style="padding:0.4rem 1rem;">
            {if @editing_question_id, do: "Update Question", else: "Add Question"}
          </button>
        </div>
      </.form>
    </div>
    """
  end

  # --- Private helpers ---

  @spec assign_quiz_form(Phoenix.LiveView.Socket.t(), Quiz.t()) :: Phoenix.LiveView.Socket.t()
  defp assign_quiz_form(socket, quiz) do
    form =
      quiz
      |> Quiz.changeset(%{})
      |> to_form()

    assign(socket, quiz_form: form)
  end

  @spec create_question(Phoenix.LiveView.Socket.t(), map(), map()) ::
          {:noreply, Phoenix.LiveView.Socket.t()}
  defp create_question(socket, attrs, answer_params) do
    quiz = socket.assigns.quiz
    position = length(quiz.questions)
    attrs = Map.put(attrs, "position", position)

    case Quizzes.create_question(quiz, attrs) do
      {:ok, _question} ->
        quiz = Quizzes.get_quiz_for_user(quiz.id, socket.assigns.current_user.id)

        {:noreply,
         socket
         |> assign(quiz: quiz)
         |> reset_question_form()
         |> put_flash(:info, "Question added")}

      {:error, :unprocessable_entity, errors} ->
        form =
          %Question{}
          |> Question.changeset(attrs)
          |> Map.put(:action, :validate)
          |> to_form()

        {:noreply,
         assign(socket, question_form: form, answer_params: answer_params, form_errors: errors)}
    end
  end

  @spec update_question(Phoenix.LiveView.Socket.t(), String.t(), map(), map()) ::
          {:noreply, Phoenix.LiveView.Socket.t()}
  defp update_question(socket, question_id, attrs, answer_params) do
    quiz = socket.assigns.quiz
    question = Enum.find(quiz.questions, &(&1.id == question_id))

    if question do
      attrs = Map.update(attrs, "answers", [], &merge_answer_ids(question.answers, &1))

      case Quizzes.update_question(question, attrs) do
        {:ok, _question} ->
          quiz = Quizzes.get_quiz_for_user(quiz.id, socket.assigns.current_user.id)

          {:noreply,
           socket
           |> assign(quiz: quiz)
           |> reset_question_form()
           |> put_flash(:info, "Question updated")}

        {:error, :unprocessable_entity, errors} ->
          form =
            question
            |> Question.changeset(attrs)
            |> Map.put(:action, :validate)
            |> to_form()

          {:noreply,
           assign(socket, question_form: form, answer_params: answer_params, form_errors: errors)}
      end
    else
      {:noreply, socket |> reset_question_form() |> put_flash(:error, "Question not found")}
    end
  end

  @spec merge_answer_ids([ErQuiz.Quizzes.Answer.t()], [map()]) :: [map()]
  defp merge_answer_ids(existing_answers, new_answers) do
    sorted_existing = Enum.sort_by(existing_answers, & &1.position)

    new_answers
    |> Enum.with_index()
    |> Enum.map(fn {answer, idx} ->
      case Enum.at(sorted_existing, idx) do
        %{id: id} -> Map.put(answer, "id", id)
        nil -> answer
      end
    end)
  end

  @spec reset_question_form(Phoenix.LiveView.Socket.t()) :: Phoenix.LiveView.Socket.t()
  defp reset_question_form(socket) do
    assign(socket,
      editing_question_id: nil,
      question_form: build_question_form(%{}),
      answer_params: default_answer_params(2),
      answer_count: 2,
      form_errors: %{}
    )
  end

  @spec build_question_form(map()) :: Phoenix.HTML.Form.t()
  defp build_question_form(params) do
    %Question{}
    |> Question.changeset(params)
    |> to_form()
  end

  @spec answers_to_params([ErQuiz.Quizzes.Answer.t()]) :: map()
  defp answers_to_params(answers) do
    answers
    |> Enum.sort_by(& &1.position)
    |> Enum.with_index()
    |> Enum.map(fn {answer, i} ->
      {to_string(i),
       %{
         "text" => answer.text,
         "is_correct" => to_string(answer.is_correct),
         "position" => to_string(i)
       }}
    end)
    |> Map.new()
  end

  @spec default_answer_params(non_neg_integer()) :: map()
  defp default_answer_params(count) do
    for i <- 0..(count - 1), into: %{} do
      {to_string(i), %{"text" => "", "is_correct" => "false", "position" => to_string(i)}}
    end
  end

  @spec normalize_answers(map()) :: [map()]
  defp normalize_answers(answers) do
    answers
    |> Enum.sort_by(fn {k, _} -> String.to_integer(k) end)
    |> Enum.map(fn {_k, v} ->
      %{
        "text" => v["text"] || "",
        "is_correct" => v["is_correct"] == "true",
        "position" => parse_int(v["position"], 0)
      }
    end)
  end

  @spec format_error(list() | String.t()) :: String.t()
  defp format_error(errors) when is_list(errors), do: Enum.join(errors, ", ")
  defp format_error(error) when is_binary(error), do: error
  defp format_error(_), do: ""

  @spec parse_int(String.t() | integer() | nil, integer()) :: integer()
  defp parse_int(val, default) when is_binary(val) do
    case Integer.parse(val) do
      {int, _} -> int
      :error -> default
    end
  end

  defp parse_int(val, _default) when is_integer(val), do: val
  defp parse_int(_, default), do: default
end
