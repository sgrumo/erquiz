defmodule ErQuizWeb.Display.RoomLive do
  @moduledoc "Public display LiveView for projecting quiz content to players."

  use ErQuizWeb, :live_view

  import ErQuizWeb.GameComponents,
    only: [
      display_leaderboard: 1,
      answer_color: 1,
      bar_width: 2,
      format_time: 1,
      countdown_timer: 1
    ]

  alias ErQuiz.Rooms
  alias ErQuizWeb.QRCode

  @impl true
  @spec mount(map(), map(), Phoenix.LiveView.Socket.t()) ::
          {:ok, Phoenix.LiveView.Socket.t()} | {:ok, Phoenix.LiveView.Socket.t(), keyword()}
  def mount(%{"room_id" => room_id}, _session, socket) do
    case Rooms.get_room_state(room_id) do
      {:ok, state} ->
        if connected?(socket) do
          Phoenix.PubSub.subscribe(ErQuiz.PubSub, "room:#{room_id}")
        end

        join_url = ErQuizWeb.Endpoint.url() <> "/play/#{room_id}"
        qr_svg = QRCode.generate_svg(join_url)

        {:ok,
         assign(socket,
           room_id: room_id,
           join_url: join_url,
           qr_svg: qr_svg,
           display_phase: state.game.phase,
           game_data: nil,
           answer_count: 0,
           page_title: "ErQuiz",
           found: true
         ), layout: false}

      {:error, :room_not_found} ->
        {:ok,
         assign(socket,
           room_id: room_id,
           found: false,
           display_phase: :lobby,
           game_data: nil,
           answer_count: 0,
           page_title: "Room Not Found"
         ), layout: false}
    end
  end

  @impl true
  @spec handle_info(term(), Phoenix.LiveView.Socket.t()) ::
          {:noreply, Phoenix.LiveView.Socket.t()}
  def handle_info({:game_state_updated, data}, socket) do
    {:noreply,
     assign(socket, display_phase: data.phase, game_data: data, answer_count: data.answer_count)}
  end

  def handle_info({:answer_count_updated, count}, socket) do
    {:noreply, assign(socket, answer_count: count)}
  end

  def handle_info({:game_stopped, _}, socket) do
    {:noreply, assign(socket, display_phase: :lobby, game_data: nil, answer_count: 0)}
  end

  def handle_info({:timer_expired, _}, socket), do: {:noreply, socket}
  def handle_info({:room_state_updated, _state}, socket), do: {:noreply, socket}
  def handle_info({:player_accepted, _id}, socket), do: {:noreply, socket}
  def handle_info({:player_banned, _id}, socket), do: {:noreply, socket}
  def handle_info({:answer_acknowledged, _id}, socket), do: {:noreply, socket}

  @impl true
  @spec render(map()) :: Phoenix.LiveView.Rendered.t()
  def render(assigns) do
    ~H"""
    <style>
      * { margin: 0; padding: 0; box-sizing: border-box; }
      body {
        min-height: 100vh;
        display: flex;
        flex-direction: column;
        align-items: center;
        justify-content: center;
        font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
        background: #f8f9fa;
        color: #333;
      }
      .display-container {
        width: 100%;
        max-width: 900px;
        padding: 2rem;
      }
    </style>
    <div class="display-container">
      <%= if @found do %>
        <%= case @display_phase do %>
          <% :lobby -> %>
            <.lobby_display qr_svg={@qr_svg} join_url={@join_url} />
          <% :question -> %>
            <.question_display game_data={@game_data} answer_count={@answer_count} />
          <% :reveal -> %>
            <.reveal_display game_data={@game_data} />
          <% :stats -> %>
            <.stats_display game_data={@game_data} />
          <% :finished -> %>
            <.finished_display game_data={@game_data} />
        <% end %>
      <% else %>
        <p style="text-align:center;font-size:1.5rem;color:#999;">Room not found or has been closed.</p>
      <% end %>
    </div>
    """
  end

  # --- Phase components ---

  @spec lobby_display(map()) :: Phoenix.LiveView.Rendered.t()
  defp lobby_display(assigns) do
    ~H"""
    <div style="text-align:center;">
      <h1 style="font-size:2.5rem;margin-bottom:2rem;">Scan to Join</h1>
      <div style="display:inline-block;background:#fff;padding:2rem;border-radius:16px;box-shadow:0 4px 24px rgba(0,0,0,0.1);">
        <div style="width:300px;height:300px;">
          {Phoenix.HTML.raw(@qr_svg)}
        </div>
      </div>
      <p style="margin-top:1.5rem;font-family:monospace;font-size:1.25rem;color:#555;word-break:break-all;user-select:all;">
        {@join_url}
      </p>
      <p style="margin-top:0.75rem;color:#888;font-size:1.1rem;">Scan the QR code or visit the link to join the quiz.</p>
    </div>
    """
  end

  @spec question_display(map()) :: Phoenix.LiveView.Rendered.t()
  defp question_display(assigns) do
    ~H"""
    <div>
      <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:1.5rem;">
        <h1 style="font-size:1.5rem;margin:0;">
          Question {@game_data.current_question_index + 1}/{@game_data.total_questions}
        </h1>
        <.countdown_timer
          id="display-countdown"
          started_at={@game_data.question_started_at}
          duration={@game_data.question.duration}
          style="font-size:2rem;"
          label="s"
        />
        <span style="font-size:1.2rem;color:#666;">
          {@answer_count}/{@game_data.total_players} answered
        </span>
      </div>

      <div style="background:#fff;padding:2rem;border-radius:12px;box-shadow:0 2px 12px rgba(0,0,0,0.08);margin-bottom:2rem;text-align:center;">
        <p style="font-size:2rem;font-weight:700;margin:0;">{@game_data.question.text}</p>
      </div>

      <div style="display:grid;grid-template-columns:1fr 1fr;gap:1rem;">
        <%= for {answer, idx} <- Enum.with_index(@game_data.question.answers) do %>
          <div style={"padding:1.5rem;border-radius:12px;background:#{answer_color(idx)};color:#fff;font-size:1.3rem;font-weight:600;text-align:center;"}>
            {answer.text}
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  @spec reveal_display(map()) :: Phoenix.LiveView.Rendered.t()
  defp reveal_display(assigns) do
    ~H"""
    <div>
      <h1 style="font-size:1.5rem;margin-bottom:1.5rem;">
        Question {@game_data.current_question_index + 1}/{@game_data.total_questions}
      </h1>

      <div style="background:#fff;padding:2rem;border-radius:12px;box-shadow:0 2px 12px rgba(0,0,0,0.08);margin-bottom:2rem;text-align:center;">
        <p style="font-size:2rem;font-weight:700;margin:0;">{@game_data.question.text}</p>
      </div>

      <div style="display:grid;grid-template-columns:1fr 1fr;gap:1rem;">
        <%= for {answer, idx} <- Enum.with_index(@game_data.question.answers) do %>
          <div style={"padding:1.5rem;border-radius:12px;font-size:1.3rem;font-weight:600;text-align:center;color:#fff;#{if answer.is_correct, do: "background:#2e7d32;border:3px solid #1b5e20;", else: "background:#{answer_color(idx)};opacity:0.4;"}"}>
            {answer.text}
            <%= if answer.is_correct do %>
              <span style="margin-left:0.5rem;">&#10003;</span>
            <% end %>
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  @spec stats_display(map()) :: Phoenix.LiveView.Rendered.t()
  defp stats_display(assigns) do
    ~H"""
    <div>
      <h1 style="font-size:1.5rem;margin-bottom:1.5rem;text-align:center;">Statistics</h1>

      <div style="margin-bottom:2rem;">
        <h2 style="font-size:1.2rem;margin-bottom:1rem;">Answer Distribution</h2>
        <div style="display:grid;gap:0.75rem;">
          <%= for item <- @game_data.answer_distribution do %>
            <div style="display:flex;align-items:center;gap:1rem;">
              <div style="width:180px;font-size:1.1rem;font-weight:600;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;">
                {item.text}
                <%= if item.is_correct do %>
                  <span style="color:#2e7d32;"> &#10003;</span>
                <% end %>
              </div>
              <div style="flex:1;background:#eee;border-radius:6px;height:36px;position:relative;">
                <div style={"height:100%;border-radius:6px;background:#{if item.is_correct, do: "#4caf50", else: "#e57373"};width:#{bar_width(item.count, @game_data.total_players)}%;transition:width 0.3s;"}>
                </div>
              </div>
              <div style="width:50px;text-align:right;font-size:1.2rem;font-weight:700;">{item.count}</div>
            </div>
          <% end %>
        </div>
      </div>

      <div style="display:flex;gap:2rem;justify-content:center;margin-bottom:2rem;">
        <div style="background:#fff;padding:1rem 2rem;border-radius:12px;box-shadow:0 2px 8px rgba(0,0,0,0.08);text-align:center;">
          <div style="font-size:2rem;font-weight:700;">{format_time(@game_data.time_metrics.fastest)}s</div>
          <div style="color:#666;">Fastest</div>
        </div>
        <div style="background:#fff;padding:1rem 2rem;border-radius:12px;box-shadow:0 2px 8px rgba(0,0,0,0.08);text-align:center;">
          <div style="font-size:2rem;font-weight:700;">{format_time(@game_data.time_metrics.average)}s</div>
          <div style="color:#666;">Average</div>
        </div>
        <div style="background:#fff;padding:1rem 2rem;border-radius:12px;box-shadow:0 2px 8px rgba(0,0,0,0.08);text-align:center;">
          <div style="font-size:2rem;font-weight:700;">{format_time(@game_data.time_metrics.slowest)}s</div>
          <div style="color:#666;">Slowest</div>
        </div>
      </div>

      <.display_leaderboard leaderboard={@game_data.leaderboard} />
    </div>
    """
  end

  @spec finished_display(map()) :: Phoenix.LiveView.Rendered.t()
  defp finished_display(assigns) do
    ~H"""
    <div style="text-align:center;">
      <h1 style="font-size:2.5rem;margin-bottom:2rem;">Quiz Finished!</h1>
      <.display_leaderboard leaderboard={@game_data.leaderboard} />
      <p style="margin-top:2rem;color:#888;font-size:1.2rem;">Thanks for playing!</p>
    </div>
    """
  end
end
