defmodule ErQuizWeb.Layouts do
  @moduledoc "Layout components for LiveView rendering."

  use Phoenix.Component

  import Plug.CSRFProtection, only: [get_csrf_token: 0]

  embed_templates "layouts/*"
end
