defmodule ErQuizWeb.RoomLive do
  @moduledoc "LiveView for admin room monitoring and game control."

  use ErQuizWeb, :live_view

  import ErQuizWeb.GameComponents

  alias ErQuiz.Rooms

  @impl true
  @spec mount(map(), map(), Phoenix.LiveView.Socket.t()) ::
          {:ok, Phoenix.LiveView.Socket.t()} | {:ok, Phoenix.LiveView.Socket.t(), keyword()}
  def mount(%{"room_id" => room_id}, _session, socket) do
    case Rooms.get_room_state(room_id) do
      {:ok, state} ->
        if connected?(socket) do
          Phoenix.PubSub.subscribe(ErQuiz.PubSub, "room:#{room_id}")
        end

        {:ok,
         assign(socket,
           room_id: room_id,
           room_state: state,
           game_phase: state.game.phase,
           game_data: nil,
           answer_count: 0,
           page_title: "Room #{String.slice(room_id, 0..7)}"
         )}

      {:error, :room_not_found} ->
        {:ok,
         socket
         |> put_flash(:error, "Room not found")
         |> assign(
           room_id: room_id,
           room_state: nil,
           game_phase: :lobby,
           game_data: nil,
           answer_count: 0,
           page_title: "Room Not Found"
         )}
    end
  end

  @impl true
  @spec handle_event(String.t(), map(), Phoenix.LiveView.Socket.t()) ::
          {:noreply, Phoenix.LiveView.Socket.t()}

  # --- Lobby events ---

  def handle_event("accept_player", %{"id" => player_id}, socket) do
    case Rooms.accept_player(socket.assigns.room_id, player_id) do
      {:ok, _state} ->
        {:noreply, put_flash(socket, :info, "Player accepted")}

      {:error, :room_full} ->
        {:noreply, put_flash(socket, :error, "Room is full")}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "Could not accept player")}
    end
  end

  def handle_event("reject_player", %{"id" => player_id}, socket) do
    case Rooms.remove_player(socket.assigns.room_id, player_id) do
      {:ok, _state} ->
        {:noreply, put_flash(socket, :info, "Player rejected")}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "Could not reject player")}
    end
  end

  # --- Game events ---

  def handle_event("start_game", _params, socket) do
    case Rooms.start_game(socket.assigns.room_id) do
      {:ok, _data} ->
        {:noreply, socket}

      {:error, :no_players} ->
        {:noreply, put_flash(socket, :error, "Accept at least one player before starting")}

      {:error, :no_questions} ->
        {:noreply, put_flash(socket, :error, "Quiz has no questions")}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "Could not start game")}
    end
  end

  def handle_event("reveal_answer", _params, socket) do
    case Rooms.reveal_answer(socket.assigns.room_id) do
      {:ok, _data} -> {:noreply, socket}
      {:error, _reason} -> {:noreply, put_flash(socket, :error, "Could not reveal answer")}
    end
  end

  def handle_event("show_stats", _params, socket) do
    case Rooms.show_stats(socket.assigns.room_id) do
      {:ok, _data} -> {:noreply, socket}
      {:error, _reason} -> {:noreply, put_flash(socket, :error, "Could not show stats")}
    end
  end

  def handle_event("next_question", _params, socket) do
    case Rooms.next_question(socket.assigns.room_id) do
      {:ok, _data} -> {:noreply, socket}
      {:error, _reason} -> {:noreply, put_flash(socket, :error, "Could not advance")}
    end
  end

  def handle_event("stop_game", _params, socket) do
    case Rooms.stop_game(socket.assigns.room_id) do
      {:ok, _state} ->
        {:noreply, put_flash(socket, :info, "Game stopped")}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "Could not stop game")}
    end
  end

  def handle_event("close_room", _params, socket) do
    Rooms.close_room(socket.assigns.room_id)
    {:noreply, push_navigate(socket, to: ~p"/admin")}
  end

  @impl true
  @spec handle_info(term(), Phoenix.LiveView.Socket.t()) ::
          {:noreply, Phoenix.LiveView.Socket.t()}
  def handle_info({:room_state_updated, state}, socket) do
    {:noreply, assign(socket, room_state: state, game_phase: state.game.phase)}
  end

  def handle_info({:game_state_updated, data}, socket) do
    {:noreply,
     assign(socket, game_phase: data.phase, game_data: data, answer_count: data.answer_count)}
  end

  def handle_info({:answer_count_updated, count}, socket) do
    {:noreply, assign(socket, answer_count: count)}
  end

  def handle_info({:game_stopped, _}, socket) do
    case Rooms.get_room_state(socket.assigns.room_id) do
      {:ok, state} ->
        {:noreply,
         assign(socket, room_state: state, game_phase: :lobby, game_data: nil, answer_count: 0)}

      {:error, _} ->
        {:noreply, assign(socket, game_phase: :lobby, game_data: nil, answer_count: 0)}
    end
  end

  def handle_info({:timer_expired, _}, socket), do: {:noreply, socket}
  def handle_info({:player_accepted, _player_id}, socket), do: {:noreply, socket}
  def handle_info({:player_banned, _player_id}, socket), do: {:noreply, socket}
  def handle_info({:answer_acknowledged, _player_id}, socket), do: {:noreply, socket}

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
      <%= if @room_state do %>
        <%= case @game_phase do %>
          <% :lobby -> %>
            <.lobby_view {assigns} />
          <% :question -> %>
            <.question_view {assigns} />
          <% :reveal -> %>
            <.reveal_view {assigns} />
          <% :stats -> %>
            <.stats_view {assigns} />
          <% :finished -> %>
            <.finished_view {assigns} />
        <% end %>
      <% else %>
        <p>Room not found or has been closed.</p>
      <% end %>
    </div>
    """
  end

  # --- Phase components ---

  @spec lobby_view(map()) :: Phoenix.LiveView.Rendered.t()
  defp lobby_view(assigns) do
    ~H"""
    <div style="display:flex;gap:2rem;margin-bottom:2rem;">
      <div style="background:#f9f9f9;padding:1rem 1.5rem;border-radius:8px;border:1px solid #ddd;text-align:center;">
        <div style="font-size:2rem;font-weight:700;">{map_size(@room_state.pending)}</div>
        <div style="color:#666;font-size:0.85rem;">Pending</div>
      </div>
      <div style="background:#f9f9f9;padding:1rem 1.5rem;border-radius:8px;border:1px solid #ddd;text-align:center;">
        <div style="font-size:2rem;font-weight:700;">{map_size(@room_state.players)}</div>
        <div style="color:#666;font-size:0.85rem;">Accepted</div>
      </div>
    </div>

    <h3>Pending Approval</h3>
    <%= if map_size(@room_state.pending) == 0 do %>
      <p style="color:#666;margin-bottom:2rem;">No pending players.</p>
    <% else %>
      <table style="width:100%;border-collapse:collapse;margin-bottom:2rem;">
        <thead>
          <tr style="border-bottom:2px solid #333;">
            <th style="text-align:left;padding:8px;">Name</th>
            <th style="text-align:right;padding:8px;">Actions</th>
          </tr>
        </thead>
        <tbody>
          <%= for {id, player} <- @room_state.pending do %>
            <tr style="border-bottom:1px solid #ddd;background:#fffde7;">
              <td style="padding:8px;font-weight:600;">{player.name}</td>
              <td style="padding:8px;text-align:right;">
                <button type="button" phx-click="accept_player" phx-value-id={id}
                  style="padding:0.2rem 0.6rem;font-size:0.8rem;color:#2e7d32;border:1px solid #2e7d32;border-radius:4px;background:#fff;cursor:pointer;margin-right:0.5rem;">
                  Accept
                </button>
                <button type="button" phx-click="reject_player" phx-value-id={id}
                  data-confirm={"Ban player \"#{player.name}\"?"}
                  style="padding:0.2rem 0.6rem;font-size:0.8rem;color:#c00;border:1px solid #c00;border-radius:4px;background:#fff;cursor:pointer;">
                  Ban
                </button>
              </td>
            </tr>
          <% end %>
        </tbody>
      </table>
    <% end %>

    <h3>Accepted Players</h3>
    <%= if map_size(@room_state.players) == 0 do %>
      <p style="color:#666;">No accepted players yet.</p>
    <% else %>
      <table style="width:100%;border-collapse:collapse;margin-bottom:2rem;">
        <thead>
          <tr style="border-bottom:2px solid #333;">
            <th style="text-align:left;padding:8px;">Name</th>
            <th style="text-align:right;padding:8px;">Actions</th>
          </tr>
        </thead>
        <tbody>
          <%= for {_id, player} <- @room_state.players do %>
            <tr style="border-bottom:1px solid #ddd;">
              <td style="padding:8px;font-weight:600;">{player.name}</td>
              <td style="padding:8px;text-align:right;"></td>
            </tr>
          <% end %>
        </tbody>
      </table>

      <div style="margin-top:2rem;">
        <button type="button" phx-click="start_game" class="btn btn-primary"
          style="padding:0.75rem 2rem;font-size:1.1rem;font-weight:600;">
          Start Game
        </button>
      </div>
    <% end %>
    """
  end

  @spec question_view(map()) :: Phoenix.LiveView.Rendered.t()
  defp question_view(assigns) do
    ~H"""
    <div style="margin-bottom:2rem;">
      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:1rem;">
        <h2 style="margin:0;">
          Question {@game_data.current_question_index + 1}/{@game_data.total_questions}
        </h2>
        <.countdown_timer
          id="admin-countdown"
          started_at={@game_data.question_started_at}
          duration={@game_data.question.duration}
          style="font-size:1.5rem;"
          label="s"
        />
        <span style="color:#666;">
          {@answer_count}/{@game_data.total_players} answered
        </span>
      </div>

      <div style="background:#f0f7ff;padding:1.5rem;border-radius:8px;border:1px solid #cce0ff;margin-bottom:1.5rem;">
        <p style="font-size:1.3rem;font-weight:600;margin:0;">{@game_data.question.text}</p>
      </div>

      <div style="display:grid;gap:0.75rem;margin-bottom:2rem;">
        <%= for answer <- @game_data.question.answers do %>
          <div style="padding:1rem;border-radius:8px;border:1px solid #ddd;background:#f9f9f9;">
            <span style="font-weight:600;">{answer.text}</span>
            <%= if Map.has_key?(answer, :is_correct) && answer.is_correct do %>
              <span style="color:#2e7d32;margin-left:0.5rem;">&#10003; Correct</span>
            <% end %>
          </div>
        <% end %>
      </div>

      <div style="display:flex;gap:1rem;">
        <button type="button" phx-click="reveal_answer" class="btn btn-primary"
          style="padding:0.75rem 2rem;font-size:1.1rem;font-weight:600;">
          Reveal Answer
        </button>
        <button type="button" phx-click="stop_game" class="btn btn-secondary"
          data-confirm="Stop the game and return to lobby?"
          style="padding:0.75rem 2rem;font-size:1.1rem;font-weight:600;">
          Stop Game
        </button>
      </div>
    </div>
    """
  end

  @spec reveal_view(map()) :: Phoenix.LiveView.Rendered.t()
  defp reveal_view(assigns) do
    ~H"""
    <div style="margin-bottom:2rem;">
      <h2 style="margin-bottom:1rem;">
        Question {@game_data.current_question_index + 1}/{@game_data.total_questions} — Answer Revealed
      </h2>

      <div style="background:#f0f7ff;padding:1.5rem;border-radius:8px;border:1px solid #cce0ff;margin-bottom:1.5rem;">
        <p style="font-size:1.3rem;font-weight:600;margin:0;">{@game_data.question.text}</p>
      </div>

      <div style="display:grid;gap:0.75rem;margin-bottom:2rem;">
        <%= for answer <- @game_data.question.answers do %>
          <div style={"padding:1rem;border-radius:8px;border:2px solid #{if answer.is_correct, do: "#2e7d32", else: "#ddd"};background:#{if answer.is_correct, do: "#e8f5e9", else: "#f9f9f9"};"}>
            <span style="font-weight:600;">{answer.text}</span>
            <%= if answer.is_correct do %>
              <span style="color:#2e7d32;margin-left:0.5rem;">&#10003; Correct</span>
            <% end %>
            <span style="color:#888;margin-left:0.5rem;">
              ({answer_count_for(@game_data.player_answers, answer.id)} answers)
            </span>
          </div>
        <% end %>
      </div>

      <h3>Player Answers</h3>
      <table style="width:100%;border-collapse:collapse;margin-bottom:2rem;">
        <thead>
          <tr style="border-bottom:2px solid #333;">
            <th style="text-align:left;padding:8px;">Player</th>
            <th style="text-align:left;padding:8px;">Result</th>
          </tr>
        </thead>
        <tbody>
          <%= for {_pid, pa} <- @game_data.player_answers do %>
            <tr style="border-bottom:1px solid #ddd;">
              <td style="padding:8px;font-weight:600;">{pa.name}</td>
              <td style={"padding:8px;color:#{if pa.correct, do: "#2e7d32", else: "#c00"};font-weight:600;"}>
                {if pa.correct, do: "Correct", else: "Wrong"}
              </td>
            </tr>
          <% end %>
          <%= if map_size(@game_data.player_answers) < @game_data.total_players do %>
            <tr style="border-bottom:1px solid #ddd;">
              <td style="padding:8px;color:#999;" colspan="2">
                {@game_data.total_players - map_size(@game_data.player_answers)} player(s) did not answer
              </td>
            </tr>
          <% end %>
        </tbody>
      </table>

      <div style="display:flex;gap:1rem;">
        <button type="button" phx-click="show_stats" class="btn btn-primary"
          style="padding:0.75rem 2rem;font-size:1.1rem;font-weight:600;">
          Show Stats
        </button>
        <button type="button" phx-click="stop_game" class="btn btn-secondary"
          data-confirm="Stop the game and return to lobby?"
          style="padding:0.75rem 2rem;font-size:1.1rem;font-weight:600;">
          Stop Game
        </button>
      </div>
    </div>
    """
  end

  @spec stats_view(map()) :: Phoenix.LiveView.Rendered.t()
  defp stats_view(assigns) do
    ~H"""
    <div style="margin-bottom:2rem;">
      <h2 style="margin-bottom:1rem;">
        Question {@game_data.current_question_index + 1}/{@game_data.total_questions} — Statistics
      </h2>

      <.answer_histogram distribution={@game_data.answer_distribution} total_players={@game_data.total_players} />
      <.time_metrics_card metrics={@game_data.time_metrics} />
      <.leaderboard_table leaderboard={@game_data.leaderboard} />

      <div style="display:flex;gap:1rem;margin-top:2rem;">
        <%= if @game_data.current_question_index + 1 < @game_data.total_questions do %>
          <button type="button" phx-click="next_question" class="btn btn-primary"
            style="padding:0.75rem 2rem;font-size:1.1rem;font-weight:600;">
            Next Question
          </button>
        <% else %>
          <button type="button" phx-click="next_question" class="btn btn-primary"
            style="padding:0.75rem 2rem;font-size:1.1rem;font-weight:600;">
            Finish Quiz
          </button>
        <% end %>
        <button type="button" phx-click="stop_game" class="btn btn-secondary"
          data-confirm="Stop the game and return to lobby?"
          style="padding:0.75rem 2rem;font-size:1.1rem;font-weight:600;">
          Stop Game
        </button>
      </div>
    </div>
    """
  end

  @spec finished_view(map()) :: Phoenix.LiveView.Rendered.t()
  defp finished_view(assigns) do
    ~H"""
    <div style="margin-bottom:2rem;">
      <h2 style="margin-bottom:1rem;">Quiz Finished!</h2>

      <.leaderboard_table leaderboard={@game_data.leaderboard} />

      <div style="display:flex;gap:1rem;margin-top:2rem;">
        <button type="button" phx-click="stop_game" class="btn btn-primary"
          data-confirm="Stop the game and return to lobby?"
          style="padding:0.75rem 2rem;font-size:1.1rem;font-weight:600;">
          Restart Game
        </button>
        <button type="button" phx-click="close_room" class="btn btn-secondary"
          style="padding:0.75rem 2rem;font-size:1.1rem;font-weight:600;">
          Close Room
        </button>
      </div>
    </div>
    """
  end
end
