defmodule ErQuizWeb.Play.RoomLive do
  @moduledoc "Public LiveView for players to join and participate in a quiz room."

  use ErQuizWeb, :live_view

  import ErQuizWeb.GameComponents, only: [player_leaderboard: 1, countdown_timer: 1]

  alias ErQuiz.Rooms

  @impl true
  @spec mount(map(), map(), Phoenix.LiveView.Socket.t()) :: {:ok, Phoenix.LiveView.Socket.t()}
  def mount(%{"room_id" => room_id}, _session, socket) do
    phase =
      if Rooms.room_exists?(room_id) do
        :join
      else
        :not_found
      end

    {:ok,
     assign(socket,
       room_id: room_id,
       phase: phase,
       player_id: nil,
       player_name: "",
       player_count: 0,
       current_question: nil,
       selected_answer_id: nil,
       was_correct: nil,
       game_data: nil,
       page_title: "Join Quiz"
     )}
  end

  @impl true
  @spec handle_event(String.t(), map(), Phoenix.LiveView.Socket.t()) ::
          {:noreply, Phoenix.LiveView.Socket.t()}
  def handle_event("update_name", %{"name" => name}, socket) do
    {:noreply, assign(socket, player_name: name)}
  end

  def handle_event("join", %{"name" => name}, socket) do
    name = String.trim(name)

    if name == "" do
      {:noreply, put_flash(socket, :error, "Please enter a team name")}
    else
      player_id = Ecto.UUID.generate()
      player_info = %{id: player_id, name: name}

      case Rooms.join_player(socket.assigns.room_id, player_info) do
        {:ok, _state} ->
          Phoenix.PubSub.subscribe(ErQuiz.PubSub, "room:#{socket.assigns.room_id}")

          {:noreply,
           assign(socket,
             phase: :pending,
             player_id: player_id,
             player_name: name
           )}

        {:error, :banned} ->
          {:noreply, assign(socket, phase: :banned)}

        {:error, :game_in_progress} ->
          {:noreply,
           socket
           |> assign(phase: :not_found)
           |> put_flash(:error, "The quiz has already started")}

        {:error, :room_not_found} ->
          {:noreply, assign(socket, phase: :not_found)}

        {:error, _reason} ->
          {:noreply, put_flash(socket, :error, "Could not join the room")}
      end
    end
  end

  def handle_event("select_answer", %{"answer_id" => answer_id}, socket) do
    case Rooms.submit_answer(socket.assigns.room_id, socket.assigns.player_id, answer_id) do
      {:ok, _data} ->
        {:noreply, assign(socket, phase: :answered, selected_answer_id: answer_id)}

      {:error, :already_answered} ->
        {:noreply, socket}

      {:error, :time_expired} ->
        {:noreply, assign(socket, phase: :time_expired)}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "Could not submit answer")}
    end
  end

  @impl true
  @spec handle_info(term(), Phoenix.LiveView.Socket.t()) ::
          {:noreply, Phoenix.LiveView.Socket.t()}
  def handle_info({:player_accepted, player_id}, socket) do
    if player_id == socket.assigns.player_id do
      {:noreply, assign(socket, phase: :waiting)}
    else
      {:noreply, socket}
    end
  end

  def handle_info({:game_state_updated, data}, socket) do
    # Only process game events for accepted players
    if socket.assigns.phase in [:waiting, :question, :answered, :time_expired, :reveal, :stats] do
      socket = assign(socket, game_data: data)

      socket =
        case data.phase do
          :question ->
            assign(socket,
              phase: :question,
              current_question: data.question,
              selected_answer_id: nil,
              was_correct: nil
            )

          :reveal ->
            was_correct = check_player_result(data, socket.assigns.player_id)

            assign(socket,
              phase: :reveal,
              was_correct: was_correct,
              current_question: data.question
            )

          :stats ->
            assign(socket, phase: :stats)

          :finished ->
            assign(socket, phase: :finished)

          _ ->
            socket
        end

      {:noreply, socket}
    else
      {:noreply, socket}
    end
  end

  def handle_info({:room_state_updated, state}, socket) do
    {:noreply, assign(socket, player_count: map_size(state.players))}
  end

  def handle_info({:player_banned, player_id}, socket) do
    if player_id == socket.assigns.player_id do
      {:noreply, assign(socket, phase: :banned)}
    else
      {:noreply, socket}
    end
  end

  def handle_info({:timer_expired, _}, socket) do
    if socket.assigns.phase == :question do
      {:noreply, assign(socket, phase: :time_expired)}
    else
      {:noreply, socket}
    end
  end

  def handle_info({:game_stopped, _}, socket) do
    if socket.assigns.phase in [
         :waiting,
         :question,
         :answered,
         :time_expired,
         :reveal,
         :stats,
         :finished
       ] do
      {:noreply,
       assign(socket,
         phase: :waiting,
         current_question: nil,
         selected_answer_id: nil,
         was_correct: nil,
         game_data: nil
       )}
    else
      {:noreply, socket}
    end
  end

  def handle_info({:answer_count_updated, _count}, socket), do: {:noreply, socket}

  def handle_info({:answer_acknowledged, player_id}, socket) do
    if player_id == socket.assigns.player_id do
      {:noreply, assign(socket, phase: :answered)}
    else
      {:noreply, socket}
    end
  end

  @impl true
  @spec terminate(term(), Phoenix.LiveView.Socket.t()) :: :ok
  def terminate(_reason, socket) do
    if socket.assigns[:player_id] && socket.assigns[:phase] in [:pending, :waiting] do
      Rooms.leave_player(socket.assigns.room_id, socket.assigns.player_id)
    end

    :ok
  end

  @impl true
  @spec render(map()) :: Phoenix.LiveView.Rendered.t()
  def render(assigns) do
    ~H"""
    <div style="max-width:400px;margin:3rem auto;padding:0 1rem;">
      <h1 style="text-align:center;margin-bottom:2rem;">ErQuiz</h1>

      <%= case @phase do %>
        <% :join -> %>
          <.join_form player_name={@player_name} />
        <% :pending -> %>
          <.pending_view player_name={@player_name} />
        <% :waiting -> %>
          <.waiting_view player_name={@player_name} player_count={@player_count} />
        <% :question -> %>
          <.question_view question={@current_question} player_name={@player_name} game_data={@game_data} />
        <% :time_expired -> %>
          <.time_expired_view />
        <% :answered -> %>
          <.answered_view player_name={@player_name} />
        <% :reveal -> %>
          <.reveal_view question={@current_question} was_correct={@was_correct} selected_answer_id={@selected_answer_id} />
        <% :stats -> %>
          <.stats_view game_data={@game_data} />
        <% :finished -> %>
          <.finished_view game_data={@game_data} />
        <% :not_found -> %>
          <div style="text-align:center;background:#fff3f0;padding:2rem;border-radius:8px;border:1px solid #e0c0c0;">
            <h2 style="margin-top:0;">Room Not Found</h2>
            <p style="color:#666;">This room doesn't exist or has been closed.</p>
          </div>
        <% :banned -> %>
          <div style="text-align:center;background:#fff3f0;padding:2rem;border-radius:8px;border:1px solid #e0c0c0;">
            <h2 style="margin-top:0;">Removed</h2>
            <p style="color:#666;">You have been removed from this room by the host.</p>
          </div>
        <% :room_full -> %>
          <div style="text-align:center;background:#fff3f0;padding:2rem;border-radius:8px;border:1px solid #e0c0c0;">
            <h2 style="margin-top:0;">Room Full</h2>
            <p style="color:#666;">This room has reached the maximum number of players.</p>
          </div>
      <% end %>
    </div>
    """
  end

  # --- Phase components ---

  @spec join_form(map()) :: Phoenix.LiveView.Rendered.t()
  defp join_form(assigns) do
    ~H"""
    <div style="background:#f0f7ff;padding:2rem;border-radius:8px;border:1px solid #cce0ff;">
      <h2 style="margin-top:0;text-align:center;">Join the Quiz</h2>
      <form phx-submit="join" phx-change="update_name">
        <div style="margin-bottom:1rem;">
          <label for="team-name" style="display:block;font-weight:600;margin-bottom:0.5rem;">
            Team Name
          </label>
          <input
            type="text"
            id="team-name"
            name="name"
            value={@player_name}
            placeholder="Enter your team name"
            autofocus
            maxlength="30"
            style="width:100%;padding:0.75rem;border:1px solid #ccc;border-radius:4px;font-size:1.1rem;"
          />
        </div>
        <button
          type="submit"
          class="btn btn-primary"
          style="width:100%;padding:0.75rem;font-size:1.1rem;font-weight:600;"
        >
          Join
        </button>
      </form>
    </div>
    """
  end

  @spec pending_view(map()) :: Phoenix.LiveView.Rendered.t()
  defp pending_view(assigns) do
    ~H"""
    <div style="text-align:center;background:#fff8e1;padding:2rem;border-radius:8px;border:1px solid #ffe082;">
      <h2 style="margin-top:0;">Waiting for approval</h2>
      <p style="font-size:1.2rem;font-weight:600;">{@player_name}</p>
      <p style="color:#666;">The host will accept you shortly...</p>
    </div>
    """
  end

  @spec waiting_view(map()) :: Phoenix.LiveView.Rendered.t()
  defp waiting_view(assigns) do
    ~H"""
    <div style="text-align:center;background:#f0fff0;padding:2rem;border-radius:8px;border:1px solid #c0e0c0;">
      <h2 style="margin-top:0;">You're in!</h2>
      <p style="font-size:1.2rem;font-weight:600;">{@player_name}</p>
      <p style="color:#666;margin-bottom:1.5rem;">Waiting for the quiz to start...</p>
      <div style="font-size:2rem;font-weight:700;">{@player_count}</div>
      <div style="color:#666;font-size:0.85rem;">players in the room</div>
    </div>
    """
  end

  @spec question_view(map()) :: Phoenix.LiveView.Rendered.t()
  defp question_view(assigns) do
    ~H"""
    <div>
      <div style="background:#f0f7ff;padding:1.5rem;border-radius:8px;border:1px solid #cce0ff;margin-bottom:1.5rem;">
        <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:0.5rem;">
          <span style="font-size:0.9rem;color:#666;">Time remaining</span>
          <.countdown_timer
            id="player-countdown"
            started_at={@game_data.question_started_at}
            duration={@question.duration}
            style="font-size:1.5rem;"
            label=""
          />
        </div>
        <p style="font-size:1.2rem;font-weight:600;margin:0;text-align:center;">{@question.text}</p>
      </div>
      <div style="display:grid;gap:0.75rem;">
        <%= for answer <- @question.answers do %>
          <button
            type="button"
            phx-click="select_answer"
            phx-value-answer_id={answer.id}
            style="padding:1rem;border-radius:8px;border:2px solid #4285f4;background:#fff;cursor:pointer;font-size:1.1rem;font-weight:600;text-align:left;"
          >
            {answer.text}
          </button>
        <% end %>
      </div>
    </div>
    """
  end

  @spec time_expired_view(map()) :: Phoenix.LiveView.Rendered.t()
  defp time_expired_view(assigns) do
    ~H"""
    <div style="text-align:center;background:#fff8e1;padding:2rem;border-radius:8px;border:1px solid #ffe082;">
      <h2 style="margin-top:0;color:#e65100;">Time's up!</h2>
      <p style="color:#666;">Waiting for the host to reveal the answer...</p>
    </div>
    """
  end

  @spec answered_view(map()) :: Phoenix.LiveView.Rendered.t()
  defp answered_view(assigns) do
    ~H"""
    <div style="text-align:center;background:#f0f7ff;padding:2rem;border-radius:8px;border:1px solid #cce0ff;">
      <h2 style="margin-top:0;">Answer Submitted!</h2>
      <p style="font-size:1.2rem;font-weight:600;">{@player_name}</p>
      <p style="color:#666;">Waiting for the host to reveal the answer...</p>
    </div>
    """
  end

  @spec reveal_view(map()) :: Phoenix.LiveView.Rendered.t()
  defp reveal_view(assigns) do
    ~H"""
    <div>
      <%= if @was_correct do %>
        <div style="text-align:center;background:#e8f5e9;padding:1.5rem;border-radius:8px;border:2px solid #2e7d32;margin-bottom:1.5rem;">
          <h2 style="margin-top:0;color:#2e7d32;">Correct!</h2>
        </div>
      <% else %>
        <div style="text-align:center;background:#ffebee;padding:1.5rem;border-radius:8px;border:2px solid #c62828;margin-bottom:1.5rem;">
          <h2 style="margin-top:0;color:#c62828;">
            {if @selected_answer_id, do: "Wrong!", else: "Time's up!"}
          </h2>
        </div>
      <% end %>

      <div style="display:grid;gap:0.75rem;">
        <%= for answer <- @question.answers do %>
          <div style={"padding:1rem;border-radius:8px;border:2px solid #{answer_border(answer, @selected_answer_id)};background:#{answer_bg(answer, @selected_answer_id)};"}>
            <span style="font-weight:600;">{answer.text}</span>
            <%= if answer.is_correct do %>
              <span style="color:#2e7d32;margin-left:0.5rem;">&#10003;</span>
            <% end %>
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  @spec stats_view(map()) :: Phoenix.LiveView.Rendered.t()
  defp stats_view(assigns) do
    ~H"""
    <div style="text-align:center;margin-bottom:1.5rem;">
      <h2 style="margin-top:0;">Leaderboard</h2>
    </div>
    <.player_leaderboard leaderboard={@game_data.leaderboard} />
    <p style="text-align:center;color:#666;margin-top:1.5rem;">Waiting for the next question...</p>
    """
  end

  @spec finished_view(map()) :: Phoenix.LiveView.Rendered.t()
  defp finished_view(assigns) do
    ~H"""
    <div style="text-align:center;margin-bottom:1.5rem;">
      <h2 style="margin-top:0;">Quiz Finished!</h2>
    </div>
    <.player_leaderboard leaderboard={@game_data.leaderboard} />
    <p style="text-align:center;color:#666;margin-top:1.5rem;">Thanks for playing!</p>
    """
  end

  # --- Helpers ---

  @spec check_player_result(map(), String.t() | nil) :: boolean()
  defp check_player_result(_data, nil), do: false

  defp check_player_result(data, player_id) do
    case Map.get(data.player_answers || %{}, player_id) do
      %{correct: correct} -> correct
      _ -> false
    end
  end

  @spec answer_border(map(), String.t() | nil) :: String.t()
  defp answer_border(%{is_correct: true}, _), do: "#2e7d32"
  defp answer_border(%{id: id}, id) when id != nil, do: "#c62828"
  defp answer_border(_, _), do: "#ddd"

  @spec answer_bg(map(), String.t() | nil) :: String.t()
  defp answer_bg(%{is_correct: true}, _), do: "#e8f5e9"
  defp answer_bg(%{id: id}, id) when id != nil, do: "#ffebee"
  defp answer_bg(_, _), do: "#f9f9f9"
end
