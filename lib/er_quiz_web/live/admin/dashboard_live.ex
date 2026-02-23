defmodule ErQuizWeb.Admin.DashboardLive do
  @moduledoc "Admin dashboard landing page."

  use ErQuizWeb, :live_view

  alias ErQuiz.{Quizzes, Rooms}
  alias ErQuiz.Quizzes.Quiz

  @impl true
  @spec mount(map(), map(), Phoenix.LiveView.Socket.t()) :: {:ok, Phoenix.LiveView.Socket.t()}
  def mount(_params, _session, socket) do
    user_id = socket.assigns.current_user.id
    quizzes = Quizzes.list_quizzes_for_user(user_id)
    active_room = Rooms.find_active_room(user_id)

    {:ok,
     assign(socket,
       page_title: "Dashboard",
       quizzes: quizzes,
       active_room: active_room,
       show_form: false,
       form: to_form(Quiz.changeset(%Quiz{}, %{}))
     )}
  end

  @impl true
  @spec handle_event(String.t(), map(), Phoenix.LiveView.Socket.t()) ::
          {:noreply, Phoenix.LiveView.Socket.t()}
  def handle_event("toggle_create_form", _params, socket) do
    {:noreply, assign(socket, show_form: !socket.assigns.show_form)}
  end

  def handle_event("cancel_create", _params, socket) do
    {:noreply,
     assign(socket,
       show_form: false,
       form: to_form(Quiz.changeset(%Quiz{}, %{}))
     )}
  end

  def handle_event("validate_quiz", %{"quiz" => params}, socket) do
    form =
      %Quiz{}
      |> Quiz.changeset(params)
      |> Map.put(:action, :validate)
      |> to_form()

    {:noreply, assign(socket, form: form)}
  end

  def handle_event("create_quiz", %{"quiz" => params}, socket) do
    case Quizzes.create_quiz(socket.assigns.current_user, params) do
      {:ok, quiz} ->
        {:noreply,
         socket
         |> put_flash(:info, "Quiz created")
         |> push_navigate(to: ~p"/admin/quizzes/#{quiz.id}")}

      {:error, :unprocessable_entity, _errors} ->
        form =
          %Quiz{}
          |> Quiz.changeset(params)
          |> Map.put(:action, :validate)
          |> to_form()

        {:noreply, assign(socket, form: form)}
    end
  end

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
      <h1>Dashboard</h1>
      <p>Welcome, {@current_user.name || @current_user.email}.</p>

      <div :if={match?({:ok, _}, @active_room)} style="background:#fff8e1;padding:1rem 1.5rem;border-radius:8px;border:1px solid #ffe082;margin-top:1rem;">
        <div style="display:flex;align-items:center;justify-content:space-between;">
          <span style="font-weight:600;">You have an active quiz room</span>
          <a href={~p"/admin/rooms/#{elem(@active_room, 1)}"} class="btn btn-primary" style="padding:0.3rem 1rem;font-size:0.9rem;text-decoration:none;">
            Go to Room
          </a>
        </div>
      </div>

      <div style="margin-top:2rem;">
        <div style="display:flex;align-items:center;gap:1rem;margin-bottom:1rem;">
          <h2 style="margin:0;">Your Quizzes</h2>
          <button :if={!@show_form} phx-click="toggle_create_form" class="btn btn-primary" style="padding:0.25rem 0.75rem;font-size:0.85rem;">
            + New Quiz
          </button>
        </div>

        <div :if={@show_form} style="background:#f9f9f9;padding:1rem;border-radius:8px;margin-bottom:1.5rem;border:1px solid #ddd;">
          <.form for={@form} phx-change="validate_quiz" phx-submit="create_quiz">
            <div style="margin-bottom:0.75rem;">
              <label for="quiz_title" style="display:block;font-weight:600;margin-bottom:0.25rem;">Title</label>
              <input
                type="text"
                id="quiz_title"
                name="quiz[title]"
                value={@form[:title].value}
                style="width:100%;padding:0.5rem;border:1px solid #ccc;border-radius:4px;"
                phx-debounce="300"
              />
              <span :for={{msg, _} <- @form[:title].errors} style="color:red;font-size:0.85rem;">
                {msg}
              </span>
            </div>
            <div style="margin-bottom:0.75rem;">
              <label for="quiz_description" style="display:block;font-weight:600;margin-bottom:0.25rem;">Description</label>
              <textarea
                id="quiz_description"
                name="quiz[description]"
                rows="3"
                style="width:100%;padding:0.5rem;border:1px solid #ccc;border-radius:4px;"
                phx-debounce="300"
              >{@form[:description].value}</textarea>
            </div>
            <div style="display:flex;gap:0.5rem;">
              <button type="submit" class="btn btn-primary" style="padding:0.4rem 1rem;">Create</button>
              <button type="button" phx-click="cancel_create" class="btn btn-secondary" style="padding:0.4rem 1rem;">Cancel</button>
            </div>
          </.form>
        </div>

        <%= if @quizzes == [] do %>
          <p style="color:#666;">No quizzes yet. Create your first one!</p>
        <% else %>
          <table style="width:100%;border-collapse:collapse;">
            <thead>
              <tr style="border-bottom:2px solid #333;">
                <th style="text-align:left;padding:8px;">Title</th>
                <th style="text-align:left;padding:8px;">Description</th>
                <th style="text-align:left;padding:8px;">Created</th>
              </tr>
            </thead>
            <tbody>
              <%= for quiz <- @quizzes do %>
                <tr style="border-bottom:1px solid #ddd;">
                  <td style="padding:8px;">
                    <a href={~p"/admin/quizzes/#{quiz.id}"} style="font-weight:600;">{quiz.title}</a>
                  </td>
                  <td style="padding:8px;color:#666;">{quiz.description || "—"}</td>
                  <td style="padding:8px;color:#888;font-size:0.85em;">{Calendar.strftime(quiz.inserted_at, "%b %d, %Y")}</td>
                </tr>
              <% end %>
            </tbody>
          </table>
        <% end %>
      </div>
    </div>
    """
  end
end
