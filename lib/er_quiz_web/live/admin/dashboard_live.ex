defmodule ErQuizWeb.Admin.DashboardLive do
  @moduledoc "Admin dashboard landing page."

  use ErQuizWeb, :live_view

  @impl true
  @spec mount(map(), map(), Phoenix.LiveView.Socket.t()) :: {:ok, Phoenix.LiveView.Socket.t()}
  def mount(_params, _session, socket) do
    {:ok, assign(socket, page_title: "Dashboard")}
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
    </div>
    """
  end
end
