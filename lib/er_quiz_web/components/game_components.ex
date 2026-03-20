defmodule ErQuizWeb.GameComponents do
  @moduledoc "Shared function components for quiz game rendering (stats, leaderboard, histograms)."

  use Phoenix.Component

  @spec answer_histogram(map()) :: Phoenix.LiveView.Rendered.t()
  def answer_histogram(assigns) do
    ~H"""
    <div style="margin-bottom:2rem;">
      <h3>Answer Distribution</h3>
      <div style="display:grid;gap:0.5rem;">
        <%= for item <- @distribution do %>
          <div style="display:flex;align-items:center;gap:0.75rem;">
            <div style="width:200px;font-weight:600;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;">
              {item.text}
              <%= if item.is_correct do %>
                <span style="color:#2e7d32;"> &#10003;</span>
              <% end %>
            </div>
            <div style="flex:1;background:#eee;border-radius:4px;height:28px;position:relative;">
              <div style={"height:100%;border-radius:4px;background:#{if item.is_correct, do: "#4caf50", else: "#e57373"};width:#{bar_width(item.count, @total_players)}%;"}>
              </div>
            </div>
            <div style="width:40px;text-align:right;font-weight:600;">{item.count}</div>
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  @spec time_metrics_card(map()) :: Phoenix.LiveView.Rendered.t()
  def time_metrics_card(assigns) do
    ~H"""
    <div style="display:flex;gap:2rem;margin-bottom:2rem;">
      <div style="background:#f9f9f9;padding:1rem 1.5rem;border-radius:8px;border:1px solid #ddd;text-align:center;">
        <div style="font-size:1.5rem;font-weight:700;">{format_time(@metrics.fastest)}s</div>
        <div style="color:#666;font-size:0.85rem;">Fastest</div>
      </div>
      <div style="background:#f9f9f9;padding:1rem 1.5rem;border-radius:8px;border:1px solid #ddd;text-align:center;">
        <div style="font-size:1.5rem;font-weight:700;">{format_time(@metrics.average)}s</div>
        <div style="color:#666;font-size:0.85rem;">Average</div>
      </div>
      <div style="background:#f9f9f9;padding:1rem 1.5rem;border-radius:8px;border:1px solid #ddd;text-align:center;">
        <div style="font-size:1.5rem;font-weight:700;">{format_time(@metrics.slowest)}s</div>
        <div style="color:#666;font-size:0.85rem;">Slowest</div>
      </div>
    </div>
    """
  end

  @spec leaderboard_table(map()) :: Phoenix.LiveView.Rendered.t()
  def leaderboard_table(assigns) do
    ~H"""
    <div style="margin-bottom:2rem;">
      <h3>Leaderboard</h3>
      <table style="width:100%;border-collapse:collapse;">
        <thead>
          <tr style="border-bottom:2px solid #333;">
            <th style="text-align:left;padding:8px;width:40px;">#</th>
            <th style="text-align:left;padding:8px;">Player</th>
            <th style="text-align:right;padding:8px;">Score</th>
          </tr>
        </thead>
        <tbody>
          <%= for {entry, idx} <- Enum.with_index(@leaderboard) do %>
            <tr style={"border-bottom:1px solid #ddd;#{if idx == 0, do: "background:#fff8e1;", else: ""}"}>
              <td style="padding:8px;font-weight:700;">{idx + 1}</td>
              <td style="padding:8px;font-weight:600;">{entry.name}</td>
              <td style="padding:8px;text-align:right;font-weight:700;">{entry.score}</td>
            </tr>
          <% end %>
        </tbody>
      </table>
    </div>
    """
  end

  @spec player_leaderboard(map()) :: Phoenix.LiveView.Rendered.t()
  def player_leaderboard(assigns) do
    ~H"""
    <div style="background:#f9f9f9;border-radius:8px;border:1px solid #ddd;overflow:hidden;">
      <%= for {entry, idx} <- Enum.with_index(@leaderboard) do %>
        <div style={"display:flex;justify-content:space-between;padding:0.75rem 1rem;border-bottom:1px solid #eee;#{if idx == 0, do: "background:#fff8e1;", else: ""}"}>
          <span>
            <span style="font-weight:700;margin-right:0.5rem;">{idx + 1}.</span>
            <span style="font-weight:600;">{entry.name}</span>
          </span>
          <span style="font-weight:700;">{entry.score}</span>
        </div>
      <% end %>
    </div>
    """
  end

  @spec display_leaderboard(map()) :: Phoenix.LiveView.Rendered.t()
  def display_leaderboard(assigns) do
    ~H"""
    <div>
      <h2 style="font-size:1.2rem;margin-bottom:1rem;text-align:center;">Leaderboard</h2>
      <div style="background:#fff;border-radius:12px;box-shadow:0 2px 12px rgba(0,0,0,0.08);overflow:hidden;">
        <%= for {entry, idx} <- Enum.with_index(@leaderboard) do %>
          <div style={"display:flex;justify-content:space-between;padding:1rem 1.5rem;border-bottom:1px solid #eee;font-size:1.2rem;#{if idx == 0, do: "background:#fff8e1;font-size:1.4rem;", else: ""}"}>
            <span>
              <span style="font-weight:700;margin-right:0.75rem;">
                {if idx == 0, do: "\u{1F947}", else: if(idx == 1, do: "\u{1F948}", else: if(idx == 2, do: "\u{1F949}", else: "#{idx + 1}."))}
              </span>
              <span style="font-weight:600;">{entry.name}</span>
            </span>
            <span style="font-weight:700;">{entry.score}</span>
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  @spec countdown_timer(map()) :: Phoenix.LiveView.Rendered.t()
  def countdown_timer(assigns) do
    ~H"""
    <div
      id={"countdown-#{@id}"}
      phx-hook="CountdownTimer"
      data-started-at={@started_at}
      data-duration={@duration}
      style={@style}
    >
      <span data-countdown-display style="font-weight:700;font-size:inherit;">{@duration}</span>
      <span :if={@label} style="font-size:0.85em;color:#666;margin-left:0.25rem;">{@label}</span>
    </div>
    """
  end

  # --- Helpers ---

  @spec bar_width(non_neg_integer(), non_neg_integer()) :: float()
  def bar_width(_count, 0), do: 0.0
  def bar_width(count, total), do: Float.round(count / total * 100, 1)

  @spec format_time(number()) :: String.t()
  def format_time(seconds) when is_float(seconds),
    do: :erlang.float_to_binary(seconds, decimals: 1)

  def format_time(seconds) when is_integer(seconds), do: Integer.to_string(seconds)
  def format_time(_), do: "0"

  @spec answer_count_for(map(), String.t()) :: non_neg_integer()
  def answer_count_for(player_answers, answer_id) do
    Enum.count(player_answers, fn {_pid, pa} -> pa.answer_id == answer_id end)
  end

  @spec answer_color(non_neg_integer()) :: String.t()
  def answer_color(0), do: "#e53935"
  def answer_color(1), do: "#1e88e5"
  def answer_color(2), do: "#fdd835"
  def answer_color(3), do: "#43a047"
  def answer_color(4), do: "#8e24aa"
  def answer_color(_), do: "#6d4c41"
end
